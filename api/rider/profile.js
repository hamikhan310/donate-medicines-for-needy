const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/rider-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Rider email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.city_id, u.created_at, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Rider account not found."
            });
        }

        const rider = userRes.recordset[0];
        const riderId = Number(rider.user_id);

        const donCountRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.donations WHERE rider_id = @riderId AND LOWER(status) IN ('delivered', 'completed', 'sorted')",
            { riderId: riderId }
        );
        const ordCountRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.ngo_orders WHERE rider_id = @riderId AND LOWER(status) IN ('delivered', 'completed')",
            { riderId: riderId }
        );

        const completedPickups = Number(donCountRes.recordset[0]?.cnt || 0);
        const completedDeliveries = Number(ordCountRes.recordset[0]?.cnt || 0);
        const totalTrips = completedPickups + completedDeliveries;

        let memberSince = "N/A";
        if (rider.created_at) {
            memberSince = new Date(rider.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        return res.status(200).json({
            success: true,
            user_id: riderId,
            full_name: rider.full_name || "Rider",
            email: rider.email || "",
            phone: rider.phone || "N/A",
            city: rider.city_name || "N/A",
            member_since: memberSince,
            role: "Delivery Rider",
            completed_pickups: completedPickups,
            completed_deliveries: completedDeliveries,
            stat_label: "Completed Trips",
            stat_value: `${totalTrips} trips`
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;