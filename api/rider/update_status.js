const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function handleRiderStatusUpdate(req, res) {
    const taskType = String(req.body.task_type || "").trim().toLowerCase();
    const donationId = Number(req.body.donation_id || 0);
    const orderId = Number(req.body.order_id || 0);
    const rawStatus = String(req.body.status || "").trim();
    const statusLower = rawStatus.toLowerCase();

    try {
        // 1. NGO ORDER DELIVERY (Updates dbo.ngo_orders)
        if (taskType === "ngo_order") {
            const targetOrderId = orderId || Number(req.body.record_id || req.body.id || 0);
            if (!targetOrderId) {
                return res.status(400).json({ success: false, message: "order_id is required." });
            }

            let newOrderStatus = "picked_up";
            let msg = "Picked up";
            if (statusLower === "delivered" || statusLower === "completed") {
                newOrderStatus = "delivered";
                msg = "Delivered";
            }

            await queryDb(
                "UPDATE dbo.ngo_orders SET status = @status WHERE order_id = @orderId",
                { status: newOrderStatus, orderId: targetOrderId }
            );

            if (newOrderStatus === "delivered") {
                await queryDb(
                    "UPDATE dbo.users SET is_available = 1 WHERE user_id = (SELECT rider_id FROM dbo.ngo_orders WHERE order_id = @orderId)",
                    { orderId: targetOrderId }
                );
            }

            return res.status(200).json({
                success: true,
                status: newOrderStatus,
                message: msg
            });
        }

        // 2. DONATION PICKUP & WAREHOUSE DROP-OFF (Updates dbo.donations)
        const targetDonId = donationId || Number(req.body.record_id || req.body.id || 0);
        if (!targetDonId) {
            return res.status(400).json({ success: false, message: "donation_id is required." });
        }

        if (statusLower === "picked_up" || statusLower === "pickedup" || statusLower === "collected") {
            await queryDb(
                "UPDATE dbo.donations SET status = 'PickedUp' WHERE donation_id = @donId",
                { donId: targetDonId }
            );
            await queryDb(
                "UPDATE dbo.donation_items SET is_collected = 1 WHERE donation_id = @donId",
                { donId: targetDonId }
            );

            return res.status(200).json({
                success: true,
                status: "PickedUp",
                message: "Picked up"
            });
        }

        if (statusLower === "delivered" || statusLower === "completed") {
            await queryDb(
                "UPDATE dbo.donations SET status = 'delivered' WHERE donation_id = @donId",
                { donId: targetDonId }
            );
            await queryDb(
                "UPDATE dbo.users SET is_available = 1 WHERE user_id = (SELECT rider_id FROM dbo.donations WHERE donation_id = @donId)",
                { donId: targetDonId }
            );

            const donRes = await queryDb(
                "SELECT warehouse_id FROM dbo.donations WHERE donation_id = @donId",
                { donId: targetDonId }
            );
            const whId = donRes.recordset.length > 0 && donRes.recordset[0].warehouse_id
                ? Number(donRes.recordset[0].warehouse_id)
                : 1;

            const itemsRes = await queryDb(
                "SELECT item_id, medicine_id, medicine_name, quantity, expiry_date FROM dbo.donation_items WHERE donation_id = @donId",
                { donId: targetDonId }
            );

            for (const it of itemsRes.recordset || []) {
                const checkInv = await queryDb(
                    "SELECT inventory_id FROM dbo.inventory WHERE source_item_id = @itemId",
                    { itemId: Number(it.item_id) }
                );

                if (checkInv.recordset.length === 0) {
                    await queryDb(
                        "INSERT INTO dbo.inventory (warehouse_id, medicine_id, source_item_id, medicine_name, quantity, expiry_date, status) VALUES (@whId, @medId, @itemId, @medName, @qty, @expDate, 'unsorted')",
                        {
                            whId: whId,
                            medId: it.medicine_id,
                            itemId: Number(it.item_id),
                            medName: it.medicine_name || "Medicine",
                            qty: Number(it.quantity || 0),
                            expDate: it.expiry_date || null
                        }
                    );
                }
            }

            return res.status(200).json({
                success: true,
                status: "delivered",
                message: "Delivered"
            });
        }

        return res.status(400).json({ success: false, message: "Invalid status." });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
}

router.post("/rider/update-status", handleRiderStatusUpdate);
router.post("/rider/order-status", handleRiderStatusUpdate);

module.exports = router;