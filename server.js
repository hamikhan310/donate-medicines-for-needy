const express = require("express");
const cors = require("cors");
require("./db");

const app = express();
const PORT = 3000;

app.use(cors());
app.use(express.json());

// Auth Routes
app.use("/api", require("./api/auth/login"));
app.use("/api", require("./api/auth/signup"));
app.use("/api", require("./api/auth/forgot_password"));
app.use("/api", require("./api/auth/update_profile"));

// Donor Routes
app.use("/api", require("./api/donor/donate_medicine"));
app.use("/api", require("./api/donor/donor_home"));
app.use("/api", require("./api/donor/history"));
app.use("/api", require("./api/donor/profile"));
app.use("/api", require("./api/donor/track_donation"));

// Manager Routes
app.use("/api", require("./api/manager/manager_dashboard"));
app.use("/api", require("./api/manager/manager_staff"));
app.use("/api", require("./api/manager/manager_actions"));
app.use("/api", require("./api/manager/manager_profile"));

// Staff Routes
app.use("/api", require("./api/staff/staff_common"));
app.use("/api", require("./api/staff/sorter"));
app.use("/api", require("./api/staff/dispatcher"));

// Supervisor Routes
app.use("/api", require("./api/supervisor/city_transfers"));
app.use("/api", require("./api/supervisor/manager_requests"));
app.use("/api", require("./api/supervisor/profile"));
app.use("/api", require("./api/supervisor/supervisor_home_screen"));
app.use("/api", require("./api/supervisor/warehouse_managers"));

// Rider Routes
app.use("/api", require("./api/rider/rider_portal"));
app.use("/api", require("./api/rider/dashboard"));
app.use("/api", require("./api/rider/update_status"));
app.use("/api", require("./api/rider/profile"));

// NGO Routes
app.use("/api", require("./api/ngo/ngo"));
app.use("/api", require("./api/ngo/ngo_profile"));

// Support Routes
app.use("/api", require("./api/support/locations"));

app.get("/", (req, res) => {
    res.json({
        success: true,
        message: "Donate Medicines API Server is running on port 3000."
    });
});

app.use((req, res) => {
    res.status(404).json({
        success: false,
        message: `Route not found: ${req.method} ${req.originalUrl}`
    });
});

app.use((err, req, res, next) => {
    console.error("Unhandled Express Error:", err);
    res.status(500).json({
        success: false,
        message: err.message || "Internal Server Error"
    });
});

const server = app.listen(PORT, "0.0.0.0", () => {
    console.log(`Server running on http://localhost:${PORT}`);
});

server.on("error", (err) => {
    console.error("Server Listen Error:", err);
});

process.on("uncaughtException", (err) => {
    console.error("Uncaught Exception:", err);
});

process.on("unhandledRejection", (reason) => {
    console.error("Unhandled Rejection:", reason);
});

setInterval(() => {}, 1 << 30);