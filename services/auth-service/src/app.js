const express = require("express");
const cors = require("cors");
const helmet = require("helmet");

const pool = require("./config/database");

const authRoutes = require("./routes/authRoutes");

const {
    notFound,
    errorHandler
} = require("./middleware/errorMiddleware");

const app = express();

app.use(helmet());

app.use(cors());

app.use(express.json());

app.get("/health", (req, res) => {

    res.status(200).json({
        success: true,
        service: "auth-service",
        status: "healthy"
    });

});


// Readiness check - verifies PostgreSQL connectivity
app.get("/ready", async (req, res) => {
    try {
        await pool.query("SELECT 1");

        res.status(200).json({
            success: true,
            service: "auth-service",
            status: "ready",
            database: "connected"
        });

    } catch (error) {
        res.status(503).json({
            success: false,
            service: "auth-service",
            status: "not_ready",
            database: "disconnected"
        });
    }
});


app.use("/api/auth", authRoutes);

// Error handling
app.use(notFound);

app.use(errorHandler);

module.exports = app;
