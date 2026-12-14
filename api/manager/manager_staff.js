const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function dateStr(val) {
    if (!val) {
        return "";
    }
    if (val instanceof Date) {
        if (Number.isNaN(val.getTime())) {
            return "";
        }
        return val.toISOString().slice(0, 10);
    }
    return String(val).slice(0, 10);
}

async function isRiderBusy(riderId) {
    const donRes = await queryDb(
        "SELECT donation_id, status FROM dbo.donations WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    for (const d of donRes.recordset || []) {
        const st = String(d.status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    const ordRes = await queryDb(
        "SELECT order_id, status FROM dbo.ngo_orders WHERE rider_id = @riderId",
        { riderId: Number(riderId) }
    );
    for (const o of ordRes.recordset || []) {
        const st = String(o.status || "").trim().toLowerCase();
        if (st && st !== "delivered" && st !== "completed" && st !== "rejected" && st !== "cancelled") {
            return true;
        }
    }

    return false;
}

async function getManagerCtx(email) {
    const cleanEmail = String(email || "").trim().toLowerCase();
    const uRes = await queryDb(
        "SELECT TOP 1 user_id, full_name, city_id FROM dbo.users WHERE LOWER(email) = @email",
        { email: cleanEmail }
    );
    if (uRes.recordset.length === 0) {
        return null;
    }

    const mgr = uRes.recordset[0];
    const cityId = Number(mgr.city_id || 0);
    const whSet = new Set();

    const byMgr = await queryDb(
        "SELECT warehouse_id FROM dbo.warehouses WHERE manager_id = @uid",
        { uid: Number(mgr.user_id) }
    );
    for (let i = 0; i < (byMgr.recordset || []).length; i++) {
        whSet.add(Number(byMgr.recordset[i].warehouse_id));
    }

    if (cityId > 0) {
        const byCity = await queryDb(
            "SELECT warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
            { cityId: cityId }
        );
        for (let i = 0; i < (byCity.recordset || []).length; i++) {
            whSet.add(Number(byCity.recordset[i].warehouse_id));
        }
    }

    return {
        user_id: Number(mgr.user_id),
        city_id: cityId,
        warehouse_ids: Array.from(whSet)
    };
}

router.get("/manager/donations/:email", async (req, res) => {
    try {
        const ctx = await getManagerCtx(req.params.email);
        if (!ctx) {
            return res.status(404).json({ success: false, message: "Manager not found." });
        }

        const donRes = await queryDb(
            "SELECT d.donation_id, d.donor_id, d.warehouse_id, d.city_id, d.medicine_name, d.quantity, d.pickup_address, d.status, du.full_name AS donor_name, r.full_name AS rider_name FROM dbo.donations d LEFT JOIN dbo.users du ON d.donor_id = du.user_id LEFT JOIN dbo.users r ON d.rider_id = r.user_id ORDER BY d.donation_id DESC"
        );
        const itemRes = await queryDb(
            "SELECT donation_id, expiry_date FROM dbo.donation_items ORDER BY item_id ASC"
        );

        const firstExpiry = {};
        const itemRows = itemRes.recordset || [];
        for (let i = 0; i < itemRows.length; i++) {
            const dId = Number(itemRows[i].donation_id);
            if (!firstExpiry[dId]) {
                firstExpiry[dId] = dateStr(itemRows[i].expiry_date);
            }
        }

        const donations = [];
        const rows = donRes.recordset || [];
        for (let i = 0; i < rows.length; i++) {
            const d = rows[i];
            const inWarehouse =
                d.warehouse_id !== null &&
                d.warehouse_id !== undefined &&
                ctx.warehouse_ids.includes(Number(d.warehouse_id));
            const inCity = ctx.city_id > 0 && Number(d.city_id || 0) === ctx.city_id;

            if (!inWarehouse && !inCity) {
                continue;
            }

            donations.push({
                donation_id: d.donation_id,
                donor_id: Number(d.donor_id || 0),
                medicine_name: d.medicine_name || "Medicine",
                quantity: Number(d.quantity || 0),
                donor_name: d.donor_name || "Donor",
                pickup_address: d.pickup_address || "",
                expiry_date: firstExpiry[Number(d.donation_id)] || "N/A",
                status: d.status || "pending",
                rider_name: d.rider_name || null
            });
        }

        return res.status(200).json({ success: true, donations: donations });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.get("/manager/active-riders/:email", async (req, res) => {
    try {
        const ctx = await getManagerCtx(req.params.email);
        if (!ctx) {
            return res.status(404).json({ success: false, message: "Manager not found." });
        }

        const result = await queryDb(
            `SELECT u.user_id, u.full_name, u.phone
             FROM dbo.users u
             INNER JOIN dbo.roles r ON u.role_id = r.role_id
             WHERE LOWER(r.role_name) = 'rider'
               AND u.city_id = @cityId
               AND LOWER(u.approval_status) = 'approved'
               AND u.is_active = 1
               AND u.is_available = 1
               AND NOT EXISTS (
                   SELECT 1 FROM dbo.donations d
                   WHERE d.rider_id = u.user_id
                     AND LOWER(ISNULL(d.status, '')) NOT IN ('delivered', 'completed', 'rejected', 'cancelled', '')
               )
               AND NOT EXISTS (
                   SELECT 1 FROM dbo.ngo_orders o
                   WHERE o.rider_id = u.user_id
                     AND LOWER(ISNULL(o.status, '')) NOT IN ('delivered', 'completed', 'rejected', 'cancelled', '')
               )
             ORDER BY u.full_name ASC`,
            { cityId: ctx.city_id }
        );

        return res.status(200).json({ success: true, riders: result.recordset || [] });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post("/manager/donation-action", async (req, res) => {
    const rawIds = Array.isArray(req.body.donation_ids) && req.body.donation_ids.length > 0
        ? req.body.donation_ids
        : [req.body.donation_id];

    const donationIds = rawIds
        .map((id) => Number(id || 0))
        .filter((id) => id > 0);

    const action = String(req.body.action || "").trim().toLowerCase();
    const riderId = Number(req.body.rider_id || 0);

    if (donationIds.length === 0) {
        return res.status(400).json({ success: false, message: "donation_id is required." });
    }

    try {
        const pendingIds = [];

        for (const id of donationIds) {
            const donRes = await queryDb(
                "SELECT TOP 1 donation_id, status FROM dbo.donations WHERE donation_id = @id",
                { id }
            );
            if (donRes.recordset.length > 0) {
                const st = String(donRes.recordset[0].status || "").trim().toLowerCase();
                if (st === "pending" || st === "") {
                    pendingIds.push(Number(donRes.recordset[0].donation_id));
                }
            }
        }

        if (pendingIds.length === 0) {
            return res.status(400).json({
                success: false,
                message: "This donation has already been processed."
            });
        }

        if (action === "rejected" || action === "reject") {
            for (const id of pendingIds) {
                await queryDb(
                    "UPDATE dbo.donations SET status = 'rejected' WHERE donation_id = @id",
                    { id }
                );
            }
            return res.status(200).json({
                success: true,
                message: pendingIds.length > 1
                    ? `${pendingIds.length} donations rejected.`
                    : "Donation rejected."
            });
        }

        if (action === "approved" || action === "approve" || action === "assign") {
            if (!riderId) {
                return res.status(400).json({
                    success: false,
                    message: "Please select a rider to assign."
                });
            }

            const riderRes = await queryDb(
                "SELECT TOP 1 u.user_id FROM dbo.users u INNER JOIN dbo.roles r ON u.role_id = r.role_id WHERE u.user_id = @rid AND LOWER(r.role_name) = 'rider' AND u.is_active = 1",
                { rid: riderId }
            );
            if (riderRes.recordset.length === 0) {
                return res.status(400).json({
                    success: false,
                    message: "Selected rider is not valid or not active."
                });
            }

            const busy = await isRiderBusy(riderId);
            if (busy) {
                return res.status(400).json({
                    success: false,
                    message: "Selected rider is currently busy on another active pickup or delivery."
                });
            }

            for (const id of pendingIds) {
                await queryDb(
                    "UPDATE dbo.donations SET rider_id = @rid, status = 'RiderAssigned' WHERE donation_id = @id",
                    { rid: riderId, id }
                );
            }

            await queryDb(
                "UPDATE dbo.users SET is_available = 0 WHERE user_id = @rid",
                { rid: riderId }
            );

            return res.status(200).json({
                success: true,
                assigned_count: pendingIds.length,
                message: pendingIds.length > 1
                    ? `Donation accepted and rider assigned to ${pendingIds.length} orders from this donor!`
                    : "Donation accepted and rider assigned!"
            });
        }

        return res.status(400).json({ success: false, message: "Invalid action." });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.get("/manager/staff/:email/:role", async (req, res) => {
    try {
        const ctx = await getManagerCtx(req.params.email);
        if (!ctx) {
            return res.status(404).json({ success: false, message: "Manager not found." });
        }

        const role = String(req.params.role || "").trim().toLowerCase();
        const result = await queryDb(
            "SELECT u.user_id, u.full_name, u.phone, u.email, u.is_active FROM dbo.users u INNER JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(r.role_name) = @role AND u.city_id = @cityId AND LOWER(u.approval_status) = 'approved' ORDER BY u.full_name ASC",
            { role: role, cityId: ctx.city_id }
        );

        return res.status(200).json({ success: true, staff: result.recordset || [] });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post("/manager/staff-toggle", async (req, res) => {
    const userId = Number(req.body.user_id || 0);
    const isActive = req.body.is_active ? 1 : 0;

    if (!userId) {
        return res.status(400).json({ success: false, message: "user_id is required." });
    }

    try {
        await queryDb(
            "UPDATE dbo.users SET is_active = @active WHERE user_id = @uid",
            { active: isActive, uid: userId }
        );
        return res.status(200).json({
            success: true,
            message: isActive ? "Staff activated!" : "Staff deactivated!"
        });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post("/manager/staff-remove", async (req, res) => {
    const userId = Number(req.body.user_id || 0);

    if (!userId) {
        return res.status(400).json({ success: false, message: "user_id is required." });
    }

    try {
        await queryDb(
            "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @uid",
            { uid: userId }
        );
        return res.status(200).json({ success: true, message: "Staff removed!" });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.get("/manager/staff-requests/:email", async (req, res) => {
    try {
        const ctx = await getManagerCtx(req.params.email);
        if (!ctx) {
            return res.status(404).json({ success: false, message: "Manager not found." });
        }

        const result = await queryDb(
            "SELECT u.user_id, u.full_name, u.phone, u.email, r.role_name FROM dbo.users u INNER JOIN dbo.roles r ON u.role_id = r.role_id WHERE LOWER(r.role_name) IN ('rider', 'dispatcher', 'sorter') AND u.city_id = @cityId AND LOWER(u.approval_status) = 'pending' ORDER BY u.user_id DESC",
            { cityId: ctx.city_id }
        );

        return res.status(200).json({ success: true, requests: result.recordset || [] });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post("/manager/staff-request-action", async (req, res) => {
    const userId = Number(req.body.user_id || 0);
    const action = String(req.body.action || "").trim().toLowerCase();

    if (!userId) {
        return res.status(400).json({ success: false, message: "user_id is required." });
    }

    try {
        const approve = action === "approved" || action === "approve" || action === "accept";

        if (approve) {
            await queryDb(
                "UPDATE dbo.users SET approval_status = 'approved', is_active = 1 WHERE user_id = @uid",
                { uid: userId }
            );
            return res.status(200).json({ success: true, message: "Staff request approved!" });
        }

        await queryDb(
            "UPDATE dbo.users SET approval_status = 'rejected', is_active = 0 WHERE user_id = @uid",
            { uid: userId }
        );
        return res.status(200).json({ success: true, message: "Staff request rejected." });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.get("/manager/warehouse/:email", async (req, res) => {
    try {
        const ctx = await getManagerCtx(req.params.email);
        if (!ctx) {
            return res.status(404).json({ success: false, message: "Manager not found." });
        }

        const invRes = await queryDb(
            "SELECT inventory_id, warehouse_id, medicine_name, chemical_formula, quantity, expiry_date, status FROM dbo.inventory ORDER BY inventory_id DESC"
        );

        const sortedItems = [];
        const unsortedItems = [];
        const rows = invRes.recordset || [];

        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            if (!ctx.warehouse_ids.includes(Number(r.warehouse_id))) {
                continue;
            }

            const qty = Number(r.quantity || 0);
            if (qty <= 0) {
                continue;
            }

            const st = String(r.status || "").trim().toLowerCase();
            const item = {
                inventory_id: r.inventory_id,
                medicine_name: r.medicine_name || "Medicine",
                chemical_formula: r.chemical_formula || "",
                quantity: qty,
                expiry_date: dateStr(r.expiry_date),
                status: r.status || ""
            };

            if (st === "sorted" || st === "verified" || st === "available") {
                sortedItems.push(item);
            } else if (st === "unsorted") {
                unsortedItems.push(item);
            }
        }

        return res.status(200).json({
            success: true,
            sorted_items: sortedItems,
            unsorted_items: unsortedItems
        });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

module.exports = router;