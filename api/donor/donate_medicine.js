const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

const MIN_DONATION_QTY = 10;
const MIN_EXPIRY_DAYS = 7;

function getRemainingDays(expiryDate) {
    if (!expiryDate) return -1;

    const raw = String(expiryDate).trim();
    const match = raw.match(/^(\d{4})-(\d{1,2})-(\d{1,2})/);
    let expUtcMs = NaN;

    if (match) {
        expUtcMs = Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
    } else {
        const parsed = new Date(raw);
        if (!Number.isNaN(parsed.getTime())) {
            expUtcMs = Date.UTC(
                parsed.getFullYear(),
                parsed.getMonth(),
                parsed.getDate()
            );
        }
    }

    if (Number.isNaN(expUtcMs)) return -1;

    const now = new Date();
    const todayUtcMs = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.floor((expUtcMs - todayUtcMs) / 86400000);
}

router.get("/donor/medicines", async (req, res) => {
    try {
        const medsRes = await queryDb(
            "SELECT medicine_id, name, category_name, generic_name, chemical_formula, medicine_type, shelf_life_months FROM dbo.medicines ORDER BY name ASC"
        );

        const rows = medsRes.recordset || [];
        const medicines = [];

        for (let i = 0; i < rows.length; i++) {
            const m = rows[i];
            medicines.push({
                medicine_id: m.medicine_id,
                name: m.name,
                generic_name: m.generic_name || m.chemical_formula || "N/A",
                medicine_type: m.medicine_type || m.category_name || "Other",
                shelf_life_months: m.shelf_life_months || 0
            });
        }

        return res.status(200).json({
            success: true,
            medicines: medicines
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.get("/donor/saved-location", async (req, res) => {
    const email = String(req.query.email || "").trim().toLowerCase();

    if (!email) {
        return res.status(400).json({
            success: false,
            message: "Email is required."
        });
    }

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 user_id, city_id, address, latitude, longitude FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donor not found."
            });
        }

        const u = userRes.recordset[0];
        return res.status(200).json({
            success: true,
            address: u.address || "",
            latitude: u.latitude != null ? Number(u.latitude) : null,
            longitude: u.longitude != null ? Number(u.longitude) : null,
            city_id: u.city_id || null
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/donor/donate-medicine", async (req, res) => {
    const email = String(req.body.email || "").trim().toLowerCase();
    const items = req.body.items;
    const medicineId = req.body.medicine_id;
    const categoryName = req.body.category_name;
    const quantity = req.body.quantity;
    const unit = req.body.unit;
    const expiryDate = req.body.expiry_date;
    const pickupAddress = req.body.pickup_address;
    const pickupLat = req.body.pickup_lat;
    const pickupLng = req.body.pickup_lng;
    const notes = req.body.notes;

    try {
        const userRes = await queryDb(
            "SELECT TOP 1 user_id, city_id, address, latitude, longitude FROM dbo.users WHERE LOWER(email) = @email",
            { email: email }
        );

        if (userRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "Donor account not found."
            });
        }

        const donor = userRes.recordset[0];
        const cityId = Number(donor.city_id || 1);

        const whRes = await queryDb(
            "SELECT TOP 1 warehouse_id FROM dbo.warehouses WHERE city_id = @cityId",
            { cityId: cityId }
        );

        let warehouseId = 1;
        if (whRes.recordset.length > 0) {
            warehouseId = Number(whRes.recordset[0].warehouse_id);
        }

        let cartItems = [];
        if (Array.isArray(items) && items.length > 0) {
            cartItems = items;
        } else {
            cartItems = [
                {
                    medicine_id: medicineId,
                    category_name: categoryName,
                    quantity: quantity,
                    unit: unit || "units",
                    expiry_date: expiryDate
                }
            ];
        }

        let latVal = 33.6844;
        if (pickupLat != null) {
            latVal = Number(pickupLat);
        } else if (donor.latitude != null) {
            latVal = Number(donor.latitude);
        }

        let lngVal = 73.0479;
        if (pickupLng != null) {
            lngVal = Number(pickupLng);
        } else if (donor.longitude != null) {
            lngVal = Number(donor.longitude);
        }

        let addrText = String(pickupAddress || "").trim();
        if (!addrText) {
            addrText = String(donor.address || "").trim();
        }
        if (!addrText) {
            addrText = "Pinned Location (" + latVal.toFixed(5) + ", " + lngVal.toFixed(5) + ")";
        }

        const resolvedItems = [];
        const medNames = [];
        let totalQty = 0;

        for (let i = 0; i < cartItems.length; i++) {
            const item = cartItems[i];
            const medId = Number(item.medicine_id);
            const qty = Number(item.quantity || 0);

            if (!medId || qty < MIN_DONATION_QTY || !item.expiry_date) {
                return res.status(400).json({
                    success: false,
                    message: `Each medicine requires valid selection, quantity >= ${MIN_DONATION_QTY}, and expiry date.`
                });
            }

            const daysLeft = getRemainingDays(item.expiry_date);
            if (daysLeft < MIN_EXPIRY_DAYS) {
                return res.status(400).json({
                    success: false,
                    message: "medicines less than 7 days cannot be donated sorry"
                });
            }

            const medRes = await queryDb(
                "SELECT TOP 1 name, medicine_type, category_name FROM dbo.medicines WHERE medicine_id = @medId",
                { medId: medId }
            );

            const medRow = medRes.recordset[0] || {};
            const medName = medRow.name || "Medicine";
            const catName = medRow.medicine_type || medRow.category_name || item.category_name || "Other";

            medNames.push(medName);
            totalQty = totalQty + qty;

            resolvedItems.push({
                medId: medId,
                medName: medName,
                catName: catName,
                qty: qty,
                unit: String(item.unit || "units"),
                expiryDate: String(item.expiry_date)
            });
        }

        const donationTitle = medNames.join(", ");

        const donationInsert = await queryDb(
            "INSERT INTO dbo.donations (donor_id, warehouse_id, city_id, pickup_address, pickup_lat, pickup_lng, notes, status, medicine_name, quantity) OUTPUT INSERTED.donation_id VALUES (@donorId, @warehouseId, @cityId, @address, @lat, @lng, @notes, 'pending', @medName, @qty)",
            {
                donorId: Number(donor.user_id),
                warehouseId: warehouseId,
                cityId: cityId,
                address: addrText,
                lat: latVal,
                lng: lngVal,
                notes: notes || "",
                medName: donationTitle,
                qty: totalQty
            }
        );

        const donationId = Number(donationInsert.recordset[0].donation_id);

        for (let i = 0; i < resolvedItems.length; i++) {
            const row = resolvedItems[i];
            await queryDb(
                "INSERT INTO dbo.donation_items (donation_id, medicine_id, medicine_name, medicine_category, quantity, unit, expiry_date, review_status, is_collected) VALUES (@donationId, @medId, @medName, @catName, @qty, @unit, @expiryDate, 'pending', 0)",
                {
                    donationId: donationId,
                    medId: row.medId,
                    medName: row.medName,
                    catName: row.catName,
                    qty: row.qty,
                    unit: row.unit,
                    expiryDate: row.expiryDate
                }
            );
        }

        return res.status(200).json({
            success: true,
            donation_id: donationId,
            message: "Donation submitted with " + resolvedItems.length + " medicine item(s)!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;