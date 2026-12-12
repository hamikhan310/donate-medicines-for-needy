const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/ngo-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.address, u.latitude, u.longitude, u.created_at, c.name AS city_name, r.role_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id LEFT JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO account not found."
            });
        }

        const u = userRes.recordset[0];

        const oRes = await queryDb(
            "SELECT COUNT(*) AS cnt FROM dbo.ngo_orders WHERE LOWER(ngo_email) = @email AND LOWER(ISNULL(status, '')) NOT IN ('rejected', 'cancelled', 'declined')",
            { email: email }
        );

        const latestOrderRes = await queryDb(
            "SELECT TOP 1 delivery_address, latitude, longitude FROM dbo.ngo_orders WHERE LOWER(ngo_email) = @email AND delivery_address IS NOT NULL AND LTRIM(RTRIM(delivery_address)) <> '' ORDER BY order_id DESC",
            { email: email }
        );

        const latestOrder = latestOrderRes.recordset[0] || {};

        let memberSince = "N/A";
        if (u.created_at) {
            memberSince = new Date(u.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        const userAddr = String(u.address || "").trim();
        const recentDeliveryAddr = String(latestOrder.delivery_address || "").trim();
        const ngoAddress = userAddr || recentDeliveryAddr || "N/A";
        const ngoMapAddress = userAddr && recentDeliveryAddr && userAddr !== recentDeliveryAddr
            ? recentDeliveryAddr
            : "";

        const lat = u.latitude ?? latestOrder.latitude;
        const lng = u.longitude ?? latestOrder.longitude;
        const ngoCoordinates = (lat !== null && lat !== undefined && lng !== null && lng !== undefined)
            ? `${Number(lat).toFixed(5)}, ${Number(lng).toFixed(5)}`
            : "N/A";

        const rawRole = String(u.role_name || "NGO").trim();

        return res.status(200).json({
            success: true,
            full_name: u.full_name || "NGO Organization",
            email: u.email || "",
            phone: u.phone || "N/A",
            city: u.city_name || "N/A",
            member_since: memberSince,
            role: rawRole.toUpperCase(),
            stat_label: "Total Orders",
            stat_value: `${oRes.recordset[0]?.cnt || 0} orders`,
            ngo_address: ngoAddress,
            ngo_map_address: ngoMapAddress,
            ngo_coordinates: ngoCoordinates
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;