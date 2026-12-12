const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

router.get("/donor-home", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    try {
        const userRes = await queryDb(
            "SELECT user_id, full_name FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donor not found!"
            });
        }

        const donor = userRes.recordset[0];
        const donorId = Number(donor.user_id);

        const donationsRes = await queryDb(
            "SELECT donation_id, medicine_name, quantity, status, pickup_address, notes, created_at FROM dbo.donations WHERE donor_id = @donorId ORDER BY donation_id DESC",
            { donorId: donorId }
        );

        const itemsRes = await queryDb(
            "SELECT di.donation_id, di.expiry_date, di.unit FROM dbo.donation_items di INNER JOIN dbo.donations d ON di.donation_id = d.donation_id WHERE d.donor_id = @donorId ORDER BY di.item_id ASC",
            { donorId: donorId }
        );

        const firstItemByDonation = {};
        const itemRows = itemsRes.recordset || [];
        for (let i = 0; i < itemRows.length; i++) {
            const row = itemRows[i];
            const dId = Number(row.donation_id);
            if (!firstItemByDonation[dId]) {
                firstItemByDonation[dId] = row;
            }
        }

        let totalDonations = 0;
        let pendingCount = 0;
        let pickupsCount = 0;
        let completedCount = 0;
        let rejectedCount = 0;
        let totalMedicinesDonated = 0;

        const donations = [];
        const donRows = donationsRes.recordset || [];

        for (let i = 0; i < donRows.length; i++) {
            const d = donRows[i];
            const dId = Number(d.donation_id);
            const rawStatus = String(d.status || "pending").trim();
            const lower = rawStatus.toLowerCase();
            const qty = Number(d.quantity || 0);
            const firstItem = firstItemByDonation[dId] || {};

            totalDonations = totalDonations + 1;

            let category = "pending";
            if (
                lower === "rejected" ||
                lower === "cancelled" ||
                lower === "declined"
            ) {
                category = "rejected";
                rejectedCount = rejectedCount + 1;
            } else if (
                lower === "completed" ||
                lower === "delivered" ||
                lower === "sorted"
            ) {
                category = "completed";
                completedCount = completedCount + 1;
            } else if (
                lower === "in transit" ||
                lower === "in_transit" ||
                lower === "picked up" ||
                lower === "picked_up" ||
                lower === "pickedup" ||
                lower === "picked" ||
                lower === "collected" ||
                lower === "en_route"
            ) {
                category = "pickups";
                pickupsCount = pickupsCount + 1;
            } else {
                category = "pending";
                pendingCount = pendingCount + 1;
            }

            if (
                lower === "collected" ||
                lower === "picked up" ||
                lower === "picked_up" ||
                lower === "pickedup" ||
                lower === "picked" ||
                lower === "in transit" ||
                lower === "in_transit" ||
                lower === "delivered" ||
                lower === "completed" ||
                lower === "sorted"
            ) {
                totalMedicinesDonated = totalMedicinesDonated + qty;
            }

            donations.push({
                donation_id: dId,
                id: "#D" + dId,
                medicine: d.medicine_name || "Medicine",
                quantity: qty,
                unit: firstItem.unit || "units",
                expiry_date: firstItem.expiry_date || null,
                pickup_address: d.pickup_address || "",
                status: rawStatus,
                category: category
            });
        }

        return res.status(200).json({
            success: true,
            donor_name: donor.full_name || "Donor",
            total_donated: totalMedicinesDonated,
            counts: {
                total: totalDonations,
                pending: pendingCount,
                pickups: pickupsCount,
                completed: completedCount,
                rejected: rejectedCount
            },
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