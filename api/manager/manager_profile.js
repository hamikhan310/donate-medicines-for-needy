const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/manager-profile", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 u.user_id, u.full_name, u.email, u.phone, u.created_at, u.city_id, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Manager account not found."
            });
        }

        const u = userRes.recordset[0];
        const wRes = await queryDb(
            "SELECT TOP 1 warehouse_id, address, map_address, latitude, longitude FROM dbo.warehouses WHERE manager_id = @uid OR city_id = @cid ORDER BY warehouse_id ASC",
            { uid: Number(u.user_id), cid: Number(u.city_id || 0) }
        );

        const wh = wRes.recordset[0] || {};
        const whId = Number(wh.warehouse_id || 0);

        const invRes = await queryDb(
            "SELECT ISNULL(SUM(quantity), 0) AS stock FROM dbo.inventory WHERE warehouse_id = @whId",
            { whId: whId }
        );

        let memberSince = "N/A";
        if (u.created_at) {
            memberSince = new Date(u.created_at).toLocaleDateString("en-GB", {
                day: "2-digit",
                month: "short",
                year: "numeric"
            });
        }

        const lat = wh.latitude !== null && wh.latitude !== undefined ? Number(wh.latitude) : null;
        const lng = wh.longitude !== null && wh.longitude !== undefined ? Number(wh.longitude) : null;
        const coordsText =
            lat !== null && lng !== null && !Number.isNaN(lat) && !Number.isNaN(lng)
                ? `${lat.toFixed(6)}, ${lng.toFixed(6)}`
                : "N/A";

        return res.status(200).json({
            success: true,
            full_name: u.full_name || "Manager",
            email: u.email || "",
            phone: u.phone || "N/A",
            city: u.city_name || "N/A",
            member_since: memberSince,
            role: "Warehouse Manager",
            stat_label: "Warehouse Stock",
            stat_value: `${invRes.recordset[0]?.stock || 0} units`,
            warehouse_id: whId || null,
            warehouse_address: wh.address || "Not assigned",
            warehouse_map_address: wh.map_address || "",
            warehouse_coordinates: coordsText,
            warehouse_lat: lat,
            warehouse_lng: lng
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;