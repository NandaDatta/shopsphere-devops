const express = require("express");
const cors = require("cors");
const helmet = require("helmet");
const rateLimit = require("express-rate-limit");
const { createProxyMiddleware } = require("http-proxy-middleware");

const app = express();

app.use(helmet());
app.use(cors());

const limiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 100,
    message: {
        success: false,
        message: "Too many requests. Please try again later."
    }
});

app.use("/api", limiter);

// Gateway health check
app.get("/health", (req, res) => {
    res.status(200).json({
        success: true,
        service: "api-gateway",
        status: "healthy"
    });
});

// Dependency readiness check
app.get("/ready", async (req, res) => {
    const services = {
        auth: process.env.AUTH_SERVICE_URL,
        product: process.env.PRODUCT_SERVICE_URL,
        order: process.env.ORDER_SERVICE_URL,
        payment: process.env.PAYMENT_SERVICE_URL
    };

    const results = await Promise.all(
        Object.entries(services).map(async ([name, url]) => {
            try {
                if (!url) {
                    throw new Error("Service URL not configured");
                }

                const response = await fetch(
                    `${url.replace(/\/$/, "")}/ready`,
                    { signal: AbortSignal.timeout(3000) }
                );

                return [name, response.ok ? "ready" : "not_ready"];
            } catch (error) {
                return [name, "not_ready"];
            }
        })
    );

    const dependencies = Object.fromEntries(results);

    const allReady = Object.values(dependencies)
        .every(status => status === "ready");

    res.status(allReady ? 200 : 503).json({
        success: allReady,
        service: "api-gateway",
        status: allReady ? "ready" : "not_ready",
        dependencies
    });
});

// Auth Service
app.use(
    createProxyMiddleware({
        pathFilter: "/api/auth",
        target: process.env.AUTH_SERVICE_URL,
        changeOrigin: true
    })
);

// Product Service
app.use(
    createProxyMiddleware({
        pathFilter: "/api/products",
        target: process.env.PRODUCT_SERVICE_URL,
        changeOrigin: true
    })
);

// Order Service
app.use(
    createProxyMiddleware({
        pathFilter: "/api/orders",
        target: process.env.ORDER_SERVICE_URL,
        changeOrigin: true
    })
);

// Payment Service
app.use(
    createProxyMiddleware({
        pathFilter: "/api/payments",
        target: process.env.PAYMENT_SERVICE_URL,
        changeOrigin: true
    })
);

// Parse JSON only after proxy routes
app.use(express.json());

module.exports = app;
