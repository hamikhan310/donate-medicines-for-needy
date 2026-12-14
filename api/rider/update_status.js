const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

async function hasOtherActiveTasks(riderId, excludeDonationIds = [], excludeOrderIds = []) {
    if (!riderId || Number(riderId) <= 0) return false;

    const donRes = await queryDb(
        "SELECT donation_id, status FROM dbo.donations WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    const exDon = new Set((excludeDonationIds || []).map((id) => Number(id)));
    for (const d of donRes.recordset || []) {
        if (exDon.has(Number(d.donation_id))) continue;
        const st = String(d.status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    const ordRes = await queryDb(
        "SELECT order_id, status FROM dbo.ngo_orders WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    const exOrd = new Set((excludeOrderIds || []).map((id) => Number(id)));
    for (const o of ordRes.recordset || []) {
        if (exOrd.has(Number(o.order_id))) continue;
        const st = String(o.status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    return false;
}

async function expandSameNgoOrderIds(initialIds) {
    const idSet = new Set(initialIds.map((id) => Number(id)).filter((id) => id > 0));
    if (idSet.size === 0) return [];

    const firstId = Array.from(idSet)[0];
    const seedRes = await queryDb(
        "SELECT TOP 1 rider_id, ngo_user_id, ngo_name FROM dbo.ngo_orders WHERE order_id = @orderId",
        { orderId: firstId }
    );
    if (seedRes.recordset.length > 0) {
        const seed = seedRes.recordset[0];
        if (seed.rider_id) {
            const siblingRes = await queryDb(
                "SELECT order_id, ngo_user_id, ngo_name, status FROM dbo.ngo_orders WHERE rider_id = @riderId",
                { riderId: Number(seed.rider_id) }
            );
            for (const row of siblingRes.recordset || []) {
                const st = String(row.status || "").trim().toLowerCase();
                if (st === "delivered" || st === "completed" || st === "rejected" || st === "cancelled") {
                    continue;
                }
                const sameUserId =
                    seed.ngo_user_id &&
                    row.ngo_user_id &&
                    Number(seed.ngo_user_id) === Number(row.ngo_user_id);
                const sameName =
                    String(seed.ngo_name || "").trim().toLowerCase() !== "" &&
                    String(seed.ngo_name || "").trim().toLowerCase() ===
                        String(row.ngo_name || "").trim().toLowerCase();

                if (sameUserId || sameName) {
                    idSet.add(Number(row.order_id));
                }
            }
        }
    }

    return Array.from(idSet);
}

async function expandSameDonorDonationIds(initialIds) {
    const idSet = new Set(initialIds.map((id) => Number(id)).filter((id) => id > 0));
    if (idSet.size === 0) return [];

    const firstId = Array.from(idSet)[0];
    const seedRes = await queryDb(
        "SELECT TOP 1 d.rider_id, d.donor_id, u.full_name AS donor_name FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id WHERE d.donation_id = @donId",
        { donId: firstId }
    );
    if (seedRes.recordset.length > 0) {
        const seed = seedRes.recordset[0];
        if (seed.rider_id) {
            const siblingRes = await queryDb(
                "SELECT d.donation_id, d.donor_id, d.status, u.full_name AS donor_name FROM dbo.donations d LEFT JOIN dbo.users u ON d.donor_id = u.user_id WHERE d.rider_id = @riderId",
                { riderId: Number(seed.rider_id) }
            );
            for (const row of siblingRes.recordset || []) {
                const st = String(row.status || "").trim().toLowerCase();
                if (st === "delivered" || st === "completed" || st === "rejected" || st === "cancelled") {
                    continue;
                }
                const sameDonorId =
                    seed.donor_id &&
                    row.donor_id &&
                    Number(seed.donor_id) === Number(row.donor_id);
                const sameName =
                    String(seed.donor_name || "").trim().toLowerCase() !== "" &&
                    String(seed.donor_name || "").trim().toLowerCase() ===
                        String(row.donor_name || "").trim().toLowerCase();

                if (sameDonorId || sameName) {
                    idSet.add(Number(row.donation_id));
                }
            }
        }
    }

    return Array.from(idSet);
}

async function handleRiderStatusUpdate(req, res) {
    const taskType = String(req.body.task_type || "").trim().toLowerCase();
    const rawStatus = String(req.body.status || "").trim();
    const statusLower = rawStatus.toLowerCase();

    try {
        // 1. NGO ORDER DELIVERY (Updates dbo.ngo_orders)
        if (taskType === "ngo_order") {
            const rawOrderIds = Array.isArray(req.body.order_ids) && req.body.order_ids.length > 0
                ? req.body.order_ids
                : [req.body.order_id || req.body.record_id || req.body.id || 0];
            const targetOrderIds = await expandSameNgoOrderIds(rawOrderIds);

            if (targetOrderIds.length === 0) {
                return res.status(400).json({ success: false, message: "order_id is required." });
            }

            const isDeliverAction = statusLower === "delivered" || statusLower === "completed";
            const newOrderStatus = isDeliverAction ? "delivered" : "picked_up";
            const msg = isDeliverAction ? "Delivered" : "Picked up";

            const riderIds = new Set();
            for (const oid of targetOrderIds) {
                const infoRes = await queryDb(
                    "SELECT TOP 1 rider_id FROM dbo.ngo_orders WHERE order_id = @orderId",
                    { orderId: oid }
                );
                if (infoRes.recordset.length > 0 && infoRes.recordset[0].rider_id) {
                    riderIds.add(Number(infoRes.recordset[0].rider_id));
                }

                await queryDb(
                    "UPDATE dbo.ngo_orders SET status = @status WHERE order_id = @orderId",
                    { status: newOrderStatus, orderId: oid }
                );
            }

            if (isDeliverAction) {
                for (const rId of riderIds) {
                    const stillBusy = await hasOtherActiveTasks(rId, [], targetOrderIds);
                    if (!stillBusy) {
                        await queryDb(
                            "UPDATE dbo.users SET is_available = 1 WHERE user_id = @riderId",
                            { riderId: rId }
                        );
                    }
                }
            }

            return res.status(200).json({
                success: true,
                status: newOrderStatus,
                updated_order_ids: targetOrderIds,
                message: msg
            });
        }

        // 2. DONATION PICKUP & WAREHOUSE DROP-OFF (Updates dbo.donations)
        const rawDonIds = Array.isArray(req.body.donation_ids) && req.body.donation_ids.length > 0
            ? req.body.donation_ids
            : [req.body.donation_id || req.body.record_id || req.body.id || 0];
        const targetDonIds = await expandSameDonorDonationIds(rawDonIds);

        if (targetDonIds.length === 0) {
            return res.status(400).json({ success: false, message: "donation_id is required." });
        }

        if (statusLower === "picked_up" || statusLower === "pickedup" || statusLower === "collected") {
            for (const donId of targetDonIds) {
                await queryDb(
                    "UPDATE dbo.donations SET status = 'PickedUp' WHERE donation_id = @donId",
                    { donId }
                );
                await queryDb(
                    "UPDATE dbo.donation_items SET is_collected = 1 WHERE donation_id = @donId",
                    { donId }
                );
            }

            return res.status(200).json({
                success: true,
                status: "PickedUp",
                updated_donation_ids: targetDonIds,
                message: "Picked up"
            });
        }

        if (statusLower === "delivered" || statusLower === "completed") {
            const riderIds = new Set();

            for (const donId of targetDonIds) {
                const donRes = await queryDb(
                    "SELECT TOP 1 warehouse_id, rider_id FROM dbo.donations WHERE donation_id = @donId",
                    { donId }
                );
                const donRow = donRes.recordset.length > 0 ? donRes.recordset[0] : {};
                if (donRow.rider_id) {
                    riderIds.add(Number(donRow.rider_id));
                }

                await queryDb(
                    "UPDATE dbo.donations SET status = 'delivered' WHERE donation_id = @donId",
                    { donId }
                );

                const whId = donRow.warehouse_id ? Number(donRow.warehouse_id) : 1;
                const itemsRes = await queryDb(
                    "SELECT item_id, medicine_id, medicine_name, quantity, expiry_date FROM dbo.donation_items WHERE donation_id = @donId",
                    { donId }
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
            }

            for (const rId of riderIds) {
                const stillBusy = await hasOtherActiveTasks(rId, targetDonIds, []);
                if (!stillBusy) {
                    await queryDb(
                        "UPDATE dbo.users SET is_available = 1 WHERE user_id = @riderId",
                        { riderId: rId }
                    );
                }
            }

            return res.status(200).json({
                success: true,
                status: "delivered",
                updated_donation_ids: targetDonIds,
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