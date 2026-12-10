const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor-profile", async (req, res) => {
    const email = String(req.query.email || "admin@gmail.com").trim().toLowerCase();

    if (email === "admin@gmail.com") {
        return res.status(200).json({
            success: true,
            full_name: "Supervisor",
            email: "admin@gmail.com",
            phone: "03000000000",
            city: "Head Office",
            member_since: "System Admin",
            role: "System Supervisor",
            stat_label: "Access Level",
            stat_value: "All Warehouses"
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.full_name, u.email, u.phone, u.created_at, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Supervisor account not found."
            });
        }

        const u = userRes.recordset[0];
        let memberSince = "N/A";
        if (u.created_at) {
            memberSince = new Date(u.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        return res.status(200).json({
            success: true,
            full_name: u.full_name || "Supervisor",
            email: u.email || email,
            phone: u.phone || "N/A",
            city: u.city_name || "Head Office",
            member_since: memberSince,
            role: "System Supervisor",
            stat_label: "Access Level",
            stat_value: "All Warehouses"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;