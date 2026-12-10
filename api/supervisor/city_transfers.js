const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/supervisor/city-transfers", async (req, res) => {
    try {
        const trRes = await queryDb(
            "SELECT t.transfer_id, t.from_warehouse_id, t.to_warehouse_id, t.order_id, t.medicine_name, t.quantity, t.from_city, t.to_city, t.status, t.created_at, fc.name AS from_wh_city, tc.name AS to_wh_city FROM dbo.stock_transfers t LEFT JOIN dbo.warehouses fw ON t.from_warehouse_id = fw.warehouse_id LEFT JOIN dbo.cities fc ON fw.city_id = fc.city_id LEFT JOIN dbo.warehouses tw ON t.to_warehouse_id = tw.warehouse_id LEFT JOIN dbo.cities tc ON tw.city_id = tc.city_id ORDER BY t.transfer_id DESC"
        );

        const transfers = [];
        const rows = trRes.recordset || [];

        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            transfers.push({
                transfer_id: r.transfer_id,
                order_id: r.order_id || null,
                from_city: r.from_city || r.from_wh_city || "Warehouse #" + (r.from_warehouse_id || ""),
                to_city: r.to_city || r.to_wh_city || "Warehouse #" + (r.to_warehouse_id || ""),
                medicine_name: r.medicine_name || "Medicine",
                quantity: Number(r.quantity || 0),
                status: r.status || "requested",
                created_at: r.created_at ? String(r.created_at).slice(0, 19).replace("T", " ") : ""
            });
        }

        return res.status(200).json({
            success: true,
            transfers: transfers
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/supervisor/city-transfers", async (req, res) => {
    const fromCity = String(req.body.from_city || "").trim();
    const toCity = String(req.body.to_city || "").trim();
    const medicineName = String(req.body.medicine_name || "").trim();
    const quantity = Number(req.body.quantity || 1);

    if (!fromCity || !toCity || !medicineName) {
        return res.status(400).json({
            success: false,
            message: "from_city, to_city, and medicine_name are required."
        });
    }

    try {
        const fromWhRes = await queryDb(
            "SELECT TOP 1 w.warehouse_id FROM dbo.warehouses w INNER JOIN dbo.cities c ON w.city_id = c.city_id WHERE LOWER(c.name) = @city",
            { city: fromCity.toLowerCase() }
        );
        const toWhRes = await queryDb(
            "SELECT TOP 1 w.warehouse_id FROM dbo.warehouses w INNER JOIN dbo.cities c ON w.city_id = c.city_id WHERE LOWER(c.name) = @city",
            { city: toCity.toLowerCase() }
        );

        const fromWhId = fromWhRes.recordset[0] ? Number(fromWhRes.recordset[0].warehouse_id) : null;
        const toWhId = toWhRes.recordset[0] ? Number(toWhRes.recordset[0].warehouse_id) : null;

        await queryDb(
            "INSERT INTO dbo.stock_transfers (from_warehouse_id, to_warehouse_id, medicine_name, quantity, from_city, to_city, status) VALUES (@fromWh, @toWh, @medName, @qty, @fromCity, @toCity, 'requested')",
            {
                fromWh: fromWhId,
                toWh: toWhId,
                medName: medicineName,
                qty: quantity,
                fromCity: fromCity,
                toCity: toCity
            }
        );

        return res.status(200).json({
            success: true,
            message: "Inter-city stock transfer created!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/supervisor/city-transfer-status", async (req, res) => {
    const transferId = Number(req.body.transfer_id);
    const status = String(req.body.status || "in_transit").trim();

    try {
        await queryDb(
            "UPDATE dbo.stock_transfers SET status = @status WHERE transfer_id = @id",
            { status: status, id: transferId }
        );

        return res.status(200).json({
            success: true,
            message: `Transfer status updated to ${status}!`
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;