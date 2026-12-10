const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/donor-history", async (req, res) => {
    try {
        const email = String(req.query.email || "").trim().toLowerCase();
        if (!email) {
            return res.status(400).json({
                success: false,
                message: "Donor email is required!"
            });
        }

        const userResult = await queryDb(
            "SELECT TOP 1 user_id FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userResult.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donor not found!"
            });
        }

        const donorId = Number(userResult.recordset[0].user_id);

        const historyResult = await queryDb(
            "SELECT donation_id, medicine_name, quantity, status, pickup_address, pickup_lat, pickup_lng, notes, created_at FROM dbo.donations WHERE donor_id = @donorId ORDER BY created_at DESC",
            { donorId: donorId }
        );

        const itemsResult = await queryDb(
            "SELECT di.donation_id, di.quantity, di.unit, di.expiry_date, di.review_status, di.medicine_category, di.medicine_name AS item_med_name, m.name AS med_name, m.generic_name, m.chemical_formula, m.medicine_type, m.category_name FROM dbo.donation_items di INNER JOIN dbo.donations d ON di.donation_id = d.donation_id LEFT JOIN dbo.medicines m ON di.medicine_id = m.medicine_id WHERE d.donor_id = @donorId ORDER BY di.donation_id ASC, di.item_id ASC",
            { donorId: donorId }
        );

        const itemsByDonation = {};
        const itemRows = itemsResult.recordset || [];

        for (let i = 0; i < itemRows.length; i++) {
            const row = itemRows[i];
            const dId = Number(row.donation_id);

            if (!itemsByDonation[dId]) {
                itemsByDonation[dId] = [];
            }

            const medName = String(row.item_med_name || row.med_name || "Medicine").trim();
            const genericName = String(row.generic_name || row.chemical_formula || "N/A").trim();
            const category = String(row.medicine_category || row.medicine_type || row.category_name || "Other").trim();

            let expStr = "N/A";
            if (row.expiry_date) {
                expStr = String(row.expiry_date).slice(0, 10);
            }

            itemsByDonation[dId].push({
                medicine_name: medName,
                generic_name: genericName || "N/A",
                category: category || "Other",
                quantity: Number(row.quantity || 0),
                unit: row.unit || "units",
                expiry_date: expStr,
                review_status: row.review_status || "pending"
            });
        }

        const donations = [];
        const donRows = historyResult.recordset || [];

        for (let i = 0; i < donRows.length; i++) {
            const d = donRows[i];
            const dId = Number(d.donation_id);
            const medItems = itemsByDonation[dId] || [];
            const firstItem = medItems[0] || {};

            let createdAtStr = "N/A";
            if (d.created_at) {
                createdAtStr = String(d.created_at).slice(0, 19).replace("T", " ");
            }

            donations.push({
                id: "#D" + dId,
                donation_id: dId,
                medicine: d.medicine_name || firstItem.medicine_name || "Medicine",
                generic_name: firstItem.generic_name || "N/A",
                category: firstItem.category || "Other",
                expiry_date: firstItem.expiry_date || "N/A",
                quantity: Number(d.quantity || 0),
                status: d.status || "pending",
                pickup_address: d.pickup_address || "N/A",
                pickup_lat: d.pickup_lat,
                pickup_lng: d.pickup_lng,
                notes: d.notes || "",
                created_at: createdAtStr,
                items: medItems
            });
        }

        return res.status(200).json({
            success: true,
            donations: donations
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            error: err.message
        });
    }
});

module.exports = router;