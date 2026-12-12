const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor-profile", async (req, res) => {
    const email = String(req.query.email || "admin@gmail.com").trim().toLowerCase();

    try {
        const whCountRes = await queryDb("SELECT COUNT(*) AS cnt FROM dbo.warehouses");
        const mgrCountRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.users u LEFT JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(ISNULL(r.role_name, '')) IN ('manager', 'warehouse manager')"
        );

        const activeWarehouses = Number(whCountRes.recordset[0]?.cnt || 0);
        const totalManagers = Number(mgrCountRes.recordset[0]?.cnt || 0);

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
                stat_value: "All Warehouses",
                active_warehouses: `${activeWarehouses} warehouses`,
                total_managers: `${totalManagers} managers`,
                office_address: "Central Supervision Hub",
                office_coordinates: "N/A"
            });
        }

        const userRes = await queryDb(
            "SELECT TOP 1 u.full_name, u.email, u.phone, u.address, u.latitude, u.longitude, u.created_at, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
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

        const cityName = u.city_name || "Head Office";
        const officeAddress = String(u.address || "").trim() || cityName;
        const officeCoordinates = (
            u.latitude !== null &&
            u.latitude !== undefined &&
            u.longitude !== null &&
            u.longitude !== undefined
        )
            ? `${Number(u.latitude).toFixed(5)}, ${Number(u.longitude).toFixed(5)}`
            : "N/A";

        return res.status(200).json({
            success: true,
            full_name: u.full_name || "Supervisor",
            email: u.email || email,
            phone: u.phone || "N/A",
            city: cityName,
            member_since: memberSince,
            role: "System Supervisor",
            stat_label: "Access Level",
            stat_value: "All Warehouses",
            active_warehouses: `${activeWarehouses} warehouses`,
            total_managers: `${totalManagers} managers`,
            office_address: officeAddress,
            office_coordinates: officeCoordinates
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;