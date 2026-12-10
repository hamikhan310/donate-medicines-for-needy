const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function handleRiderStatusUpdate(req, res) {
    const taskType = String(req.body.task_type || req.body.type || "").trim().toLowerCase();
    const donationId = Number(req.body.donation_id || 0);
    const orderId = Number(req.body.order_id || req.body.request_id || 0);
    const rawStatus = String(req.body.status || "").trim();
    const statusLower = rawStatus.toLowerCase();

    try {
        if (taskType === "donation" || donationId > 0) {
            const targetId = donationId || Number(req.body.id);
            if (!targetId) {
                return res.status(400).json({
                    success: false,
                    message: "donation_id is required."
                });
            }

            let newStatus = rawStatus || "PickedUp";

            if (
                statusLower === "picked_up" ||
                statusLower === "pickedup" ||
                statusLower === "collected"
            ) {
                newStatus = "PickedUp";
                await queryDb(
                    "UPDATE dbo.donation_items SET is_collected = 1 WHERE donation_id = @donId",
                    { donId: targetId }
                );
            } else if (statusLower === "delivered" || statusLower === "completed") {
                newStatus = "delivered";

                const donRes = await queryDb(
                    "SELECT TOP 1 * FROM dbo.donations WHERE donation_id = @donId",
                    { donId: targetId }
                );

                if (donRes.recordset.length > 0) {
                    const don = donRes.recordset[0];
                    const whId = don.warehouse_id ? Number(don.warehouse_id) : 1;

                    const itemRes = await queryDb(
                        "SELECT * FROM dbo.donation_items WHERE donation_id = @donId ORDER BY item_id ASC",
                        { donId: targetId }
                    );
                    const items = itemRes.recordset || [];

                    for (let i = 0; i < items.length; i++) {
                        const it = items[i];
                        const itemId = Number(it.item_id);
                        const medName = String(it.medicine_name || "").trim();

                        if (!medName || medName.includes(",")) {
                            continue;
                        }

                        const existsInv = await queryDb(
                            "SELECT TOP 1 inventory_id FROM dbo.inventory WHERE source_item_id = @itemId",
                            { itemId: itemId }
                        );

                        if (existsInv.recordset.length === 0) {
                            await queryDb(
                                "INSERT INTO dbo.inventory (warehouse_id, medicine_id, source_item_id, medicine_name, batch_no, quantity, expiry_date, status) VALUES (@whId, @medId, @itemId, @medName, @batchNo, @qty, @expDate, 'unsorted')",
                                {
                                    whId: whId,
                                    medId: it.medicine_id ? Number(it.medicine_id) : null,
                                    itemId: itemId,
                                    medName: medName,
                                    batchNo: it.batch_no || null,
                                    qty: Number(it.quantity || 0),
                                    expDate: it.expiry_date || null
                                }
                            );
                        }
                    }
                }
            }

            await queryDb(
                "UPDATE dbo.donations SET status = @status WHERE donation_id = @donId",
                { status: newStatus, donId: targetId }
            );

            return res.status(200).json({
                success: true,
                status: newStatus,
                message: "Donation status updated to " + newStatus + "!"
            });
        }

        const targetOrderId = orderId || Number(req.body.id);
        if (!targetOrderId) {
            return res.status(400).json({
                success: false,
                message: "order_id is required."
            });
        }

        let orderStatus = rawStatus || "picked_up";

        if (
            statusLower === "picked_up" ||
            statusLower === "pickedup" ||
            statusLower === "collected" ||
            statusLower === "en_route" ||
            statusLower === "in_transit" ||
            statusLower === "in transit"
        ) {
            orderStatus = "picked_up";
        } else if (statusLower === "delivered" || statusLower === "completed") {
            orderStatus = "delivered";
        }

        await queryDb(
            "UPDATE dbo.ngo_orders SET status = @status WHERE order_id = @orderId",
            { status: orderStatus, orderId: targetOrderId }
        );

        return res.status(200).json({
            success: true,
            status: orderStatus,
            message: "Order status updated to " + orderStatus + "!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
}

router.post("/rider/update-status", handleRiderStatusUpdate);
router.post("/rider/order-status", handleRiderStatusUpdate);

module.exports = router;