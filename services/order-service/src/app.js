const express = require("express");
const cors = require("cors");
const helmet = require("helmet");

const pool = require("./config/database");

const orderRoutes = require("./routes/orderRoutes");

const app = express();

app.use(helmet());
app.use(cors());
app.use(express.json());

app.get("/health", (req, res) => {
    res.status(200).json({
        success: true,
        service: "order-service",
        status: "healthy"
    });
});

app.get("/ready", async (req, res) => {
    try {
        await pool.query("SELECT 1");

        res.status(200).json({
            success: true,
            service: "order-service",
            status: "ready",
            database: "connected"
        });
    } catch (error) {
        res.status(503).json({
            success: false,
            service: "order-service",
            status: "not_ready",
            database: "disconnected"
        });
    }
});

app.use("/api/orders", orderRoutes);

module.exports = app;
