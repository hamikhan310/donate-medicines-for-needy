const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function cleanDate(val) {
    if (!val) {
        return "";
    }
    const s = String(val).trim();
    if (!s) {
        return "";
    }
    const d = new Date(s);
    if (Number.isNaN(d.getTime())) {
        return s.slice(0, 10);
    }
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return `${y}-${m}-${day}`;
}

function makeSqlDate(rawExpiry, extDays) {
    const txt = String(rawExpiry || "").trim();
    if (!txt) {
        return null;
    }
    const m = txt.match(/^(\d{4})-(\d{2})-(\d{2})$/);
    let dt = null;
    if (m) {
        dt = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
    } else {
        const p = new Date(txt);
        if (!Number.isNaN(p.getTime())) {
            dt = new Date(p.getFullYear(), p.getMonth(), p.getDate());
        }
    }
    if (!dt || Number.isNaN(dt.getTime())) {
        return null;
    }
    const addDays = Number(extDays || 0);
    if (addDays > 0) {
        dt.setDate(dt.getDate() + addDays);
    }
    const y = dt.getFullYear();
    const mo = String(dt.getMonth() + 1).padStart(2, "0");
    const da = String(dt.getDate()).padStart(2, "0");
    return `${y}-${mo}-${da}`;
}

async function refreshTotalMeds(whId, medId) {
    if (!whId || !medId) {
        return;
    }
    const sumRes = await queryDb(
        "SELECT COALESCE(SUM(quantity), 0) AS total_qty FROM dbo.inventory WHERE warehouse_id = @whId AND medicine_id = @medId AND LOWER(status) = 'sorted'",
        { whId: Number(whId), medId: Number(medId) }
    );
    const totalQty = Number(sumRes.recordset[0]?.total_qty || 0);
    await queryDb(
        "UPDATE dbo.inventory SET total_meds = @totalQty WHERE warehouse_id = @whId AND medicine_id = @medId",
        { totalQty: totalQty, whId: Number(whId), medId: Number(medId) }
    );
}

router.get("/staff/sorter/:email", async (req, res) => {
    const email = String(req.params.email || "").trim().toLowerCase();

    try {
        let staffName = "Sorter";
        let cityName = "City";
        let cityId = 0;

        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 u.full_name, u.city_id, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
                { email: email }
            );
            if (uRes.recordset.length > 0) {
                staffName = uRes.recordset[0].full_name || "Sorter";
                cityName = uRes.recordset[0].city_name || "City";
                cityId = Number(uRes.recordset[0].city_id || 0);
            }
        }

        let whId = 0;
        if (cityId > 0) {
            const wRes = await queryDb(
                "SELECT TOP 1 warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
                { cityId: cityId }
            );
            if (wRes.recordset.length > 0) {
                whId = Number(wRes.recordset[0].warehouse_id || 0);
            }
        }

        const invRes = await queryDb(
            "SELECT i.inventory_id, i.warehouse_id, COALESCE(i.medicine_id, m.medicine_id) AS medicine_id, i.source_item_id, i.medicine_name, i.chemical_formula, i.quantity, i.total_meds, i.expiry_date, i.status, m.name AS med_name, m.chemical_formula AS med_formula, m.shelf_life_months FROM dbo.inventory i LEFT JOIN dbo.medicines m ON i.medicine_id = m.medicine_id OR (i.medicine_id IS NULL AND LOWER(LTRIM(RTRIM(i.medicine_name))) = LOWER(LTRIM(RTRIM(m.name)))) ORDER BY i.inventory_id DESC"
        );

        const toSort = [];
        const sortedStock = [];
        const rows = invRes.recordset || [];

        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            if (whId > 0 && r.warehouse_id && Number(r.warehouse_id) !== whId) {
                continue;
            }

            const st = String(r.status || "").trim().toLowerCase();
            const qty = Number(r.quantity || 0);
            const totalMeds = Number(r.total_meds || qty);
            const months = Number(r.shelf_life_months || 0);
            const medName = String(r.medicine_name || r.med_name || "Medicine").trim();
            const formula = String(r.chemical_formula || r.med_formula || "").trim();

            if (medName.includes(",")) {
                continue;
            }

            const entry = {
                inventory_id: r.inventory_id,
                source_item_id: r.source_item_id,
                code: "#INV-" + r.inventory_id,
                medicine_name: medName,
                quantity: qty,
                total_meds: totalMeds,
                expiry_date: cleanDate(r.expiry_date),
                chemical_formula: formula,
                shelf_life_months: months,
                max_extension_days: months * 30,
                can_extend: months > 0,
                review_status: r.status || "unsorted"
            };

            if (st === "unsorted" && qty > 0) {
                toSort.push(entry);
            } else if (st === "sorted" && qty > 0) {
                sortedStock.push(entry);
            }
        }

        return res.status(200).json({
            success: true,
            staff_name: staffName,
            city_name: cityName,
            donations: toSort,
            sorted_stock: sortedStock,
            stock: sortedStock
        });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

router.post("/staff/sorter/mark-sorted", async (req, res) => {
    const invId = Number(req.body.inventory_id || 0);
    const qty = Number(req.body.quantity || 0);
    const reqFormula = String(req.body.chemical_formula || "").trim();
    const expiry = String(req.body.expiry_date || "").trim();
    const extDays = Number(req.body.extension_days || 0);
    const action = String(req.body.status || "Sorted").trim().toLowerCase();

    try {
        if (invId <= 0) {
            return res.status(400).json({ success: false, message: "inventory_id is required." });
        }

        const curRes = await queryDb(
            "SELECT TOP 1 warehouse_id, medicine_id, medicine_name FROM dbo.inventory WHERE inventory_id = @invId",
            { invId: invId }
        );

        if (curRes.recordset.length === 0) {
            return res.status(404).json({ success: false, message: "Inventory item not found." });
        }

        const whId = Number(curRes.recordset[0].warehouse_id || 0);
        let medId = Number(curRes.recordset[0].medicine_id || req.body.medicine_id || 0);
        const invMedName = String(curRes.recordset[0].medicine_name || "").trim();

        if (action === "rejected") {
            await queryDb(
                "UPDATE dbo.inventory SET status = 'rejected', quantity = 0 WHERE inventory_id = @invId",
                { invId: invId }
            );
            await refreshTotalMeds(whId, medId);
            return res.status(200).json({ success: true, message: "Item rejected." });
        }

        let medFormula = reqFormula;
        let maxExtDays = 0;

        const medRes = medId > 0
            ? await queryDb(
                "SELECT TOP 1 medicine_id, chemical_formula, shelf_life_months FROM dbo.medicines WHERE medicine_id = @medId",
                { medId: medId }
            )
            : await queryDb(
                "SELECT TOP 1 medicine_id, chemical_formula, shelf_life_months FROM dbo.medicines WHERE LOWER(LTRIM(RTRIM(name))) = LOWER(@medName)",
                { medName: invMedName }
            );

        if (medRes.recordset.length > 0) {
            medId = Number(medRes.recordset[0].medicine_id || medId);
            if (medRes.recordset[0].chemical_formula) {
                medFormula = String(medRes.recordset[0].chemical_formula).trim();
            }
            maxExtDays = Number(medRes.recordset[0].shelf_life_months || 0) * 30;
        }

        if (extDays < 0 || extDays > maxExtDays) {
            return res.status(400).json({
                success: false,
                message: `Extension days (${extDays}) cannot exceed shelf life limit (${maxExtDays} days).`
            });
        }

        const finalExpiry = makeSqlDate(expiry, extDays);

        await queryDb(
            "UPDATE dbo.inventory SET status = 'sorted', medicine_id = COALESCE(@medId, medicine_id), quantity = @qty, expiry_date = @exp, chemical_formula = @formula WHERE inventory_id = @invId",
            {
                medId: medId > 0 ? medId : null,
                qty: qty,
                exp: finalExpiry,
                formula: medFormula || null,
                invId: invId
            }
        );

        await refreshTotalMeds(whId, medId);

        return res.status(200).json({ success: true, message: "Medicine marked as sorted!" });
    } catch (err) {
        return res.status(500).json({ success: false, message: err.message });
    }
});

module.exports = router;