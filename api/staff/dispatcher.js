const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function formatSimpleDate(val) {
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

function isMedMatch(invName, orderSummary) {
    const a = String(invName || "").trim().toLowerCase();
    const b = String(orderSummary || "").trim().toLowerCase();
    if (!a || !b) {
        return false;
    }
    return a.includes(b) || b.includes(a);
}

function sumSortedStock(invRows, medicineName, whId = 0) {
    let total = 0;
    for (let i = 0; i < (invRows || []).length; i++) {
        const row = invRows[i];
        if (whId > 0 && Number(row.warehouse_id || 0) !== Number(whId)) {
            continue;
        }
        const st = String(row.status || "").trim().toLowerCase();
        const qty = Number(row.quantity || 0);
        if (st === "sorted" && qty > 0 && isMedMatch(row.medicine_name, medicineName)) {
            total = total + qty;
        }
    }
    return total;
}

function isDispatchedStatus(status) {
    const s = String(status || "").trim().toLowerCase();
    return (
        s === "van_prepared" ||
        s === "rider_assigned" ||
        s === "en_route" ||
        s === "delivered" ||
        s.includes("dispatch") ||
        s.includes("transit") ||
        s.includes("deliver") ||
        s.includes("collect") ||
        s.includes("complet")
    );
}

router.get("/staff/dispatcher/:email", async (req, res) => {
    const email = decodeURIComponent(String(req.params.email || "")).trim().toLowerCase();

    try {
        let staffName = "Dispatcher";
        let cityName = "City";
        let cityId = 0;

        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 u.full_name, u.city_id, c.name AS city_name FROM dbo.users u LEFT JOIN dbo.cities c ON u.city_id = c.city_id WHERE LOWER(u.email) = @email",
                { email: email }
            );
            if (uRes.recordset.length > 0) {
                staffName = uRes.recordset[0].full_name || "Dispatcher";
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

        const ordRes = await queryDb("SELECT * FROM dbo.ngo_orders ORDER BY order_id DESC");
        const invRes = await queryDb("SELECT * FROM dbo.inventory ORDER BY inventory_id DESC");

        const allOrders = ordRes.recordset || [];
        const allInv = invRes.recordset || [];

        const toDispatchList = [];
        const dispatchedList = [];
        const sortedStockList = [];

        for (let i = 0; i < allInv.length; i++) {
            const inv = allInv[i];
            if (whId > 0 && Number(inv.warehouse_id || 0) !== whId) {
                continue;
            }

            const st = String(inv.status || "").trim().toLowerCase();
            const qty = Number(inv.quantity || 0);
            const medName = String(inv.medicine_name || "Medicine").trim();

            if (st === "sorted" && qty > 0 && !medName.includes(",")) {
                sortedStockList.push({
                    inventory_id: inv.inventory_id,
                    medicine_name: medName,
                    chemical_formula: inv.chemical_formula || "",
                    expiry_date: formatSimpleDate(inv.expiry_date),
                    quantity: qty
                });
            }
        }

        for (let i = 0; i < allOrders.length; i++) {
            const o = allOrders[i];
            if (whId > 0 && Number(o.warehouse_id || 0) !== whId) {
                continue;
            }

            const st = String(o.status || "pending").trim().toLowerCase();
            if (st === "pending" || st === "rejected" || st === "cancelled") {
                continue;
            }

            const medSummary = o.medicines_summary || "Medicine Request";
            const reqQty = Number(o.total_quantity || o.package_count || 0);
            const availQty = sumSortedStock(allInv, medSummary, whId);
            const isShort = reqQty > 0 && availQty < reqQty;

            const entry = {
                request_id: o.order_id,
                order_id: o.order_id,
                order_code: o.order_code || "#NGO-" + o.order_id,
                ngo_name: o.ngo_name || "NGO",
                medicine_name: medSummary,
                quantity: reqQty,
                available_qty: availQty,
                is_short_stock: isShort,
                rider_id: o.rider_id || null,
                rider_name: o.rider_name || "",
                status: o.status || "stock_verified"
            };

            if (isDispatchedStatus(st)) {
                dispatchedList.push(entry);
            } else {
                toDispatchList.push(entry);
            }
        }

        return res.status(200).json({
            success: true,
            staff_name: staffName,
            city_name: cityName,
            orders: toDispatchList,
            dispatched_orders: dispatchedList,
            sorted_stock: sortedStockList
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

router.post("/staff/dispatcher/dispatch-order", async (req, res) => {
    const email = String(req.body.email || "").trim().toLowerCase();
    const requestId = Number(req.body.request_id || req.body.order_id || 0);
    const forceShort = req.body.force_short === true;

    if (!requestId) {
        return res.status(400).json({
            success: false,
            message: "request_id is required."
        });
    }

    try {
        let dispId = null;
        let dispName = "Dispatcher";

        if (email) {
            const uRes = await queryDb(
                "SELECT TOP 1 user_id, full_name FROM dbo.users WHERE LOWER(email) = @email",
                { email: email }
            );
            if (uRes.recordset.length > 0) {
                dispId = Number(uRes.recordset[0].user_id);
                dispName = uRes.recordset[0].full_name || "Dispatcher";
            }
        }

        const ordRes = await queryDb(
            "SELECT TOP 1 * FROM dbo.ngo_orders WHERE order_id = @orderId",
            { orderId: requestId }
        );

        if (ordRes.recordset.length === 0) {
            return res.status(404).json({
                success: false,
                message: "NGO order not found."
            });
        }

        const ord = ordRes.recordset[0];
        const currentStatus = String(ord.status || "").trim().toLowerCase();
        if (isDispatchedStatus(currentStatus)) {
            return res.status(400).json({
                success: false,
                message: "This order has already been dispatched by another dispatcher."
            });
        }

        const orderWhId = Number(ord.warehouse_id || 0);
        const reqQty = Number(ord.total_quantity || ord.package_count || 0);

        const invRes = await queryDb(
            "SELECT * FROM dbo.inventory ORDER BY expiry_date ASC, inventory_id ASC"
        );
        const invRows = invRes.recordset || [];
        const availQty = sumSortedStock(invRows, ord.medicines_summary, orderWhId);

        if (forceShort || (reqQty > 0 && availQty < reqQty)) {
            await queryDb(
                "UPDATE dbo.ngo_orders SET dispatcher_id = @dispId, dispatcher_name = @dispName, status = 'pending' WHERE order_id = @orderId",
                {
                    dispId: dispId,
                    dispName: dispName,
                    orderId: requestId
                }
            );

            return res.status(200).json({
                success: false,
                short_stock: true,
                message: "Short stock (" + availQty + " available vs " + reqQty + " needed). Sent back to manager."
            });
        }

        let remainingToDeduct = reqQty;
        for (let i = 0; i < invRows.length; i++) {
            if (remainingToDeduct <= 0) {
                break;
            }
            const inv = invRows[i];
            if (orderWhId > 0 && Number(inv.warehouse_id || 0) !== orderWhId) {
                continue;
            }

            const st = String(inv.status || "").trim().toLowerCase();
            const curQty = Number(inv.quantity || 0);

            if (st === "sorted" && curQty > 0 && isMedMatch(inv.medicine_name, ord.medicines_summary)) {
                const deduct = curQty >= remainingToDeduct ? remainingToDeduct : curQty;
                const newQty = curQty - deduct;
                remainingToDeduct = remainingToDeduct - deduct;

                await queryDb(
                    "UPDATE dbo.inventory SET quantity = @newQty WHERE inventory_id = @invId",
                    {
                        newQty: newQty,
                        invId: Number(inv.inventory_id)
                    }
                );
            }
        }

        await queryDb(
            "UPDATE dbo.ngo_orders SET dispatcher_id = @dispId, dispatcher_name = @dispName, status = 'van_prepared' WHERE order_id = @orderId",
            {
                dispId: dispId,
                dispName: dispName,
                orderId: requestId
            }
        );

        return res.status(200).json({
            success: true,
            message: "Order dispatched and ready for manager to assign a rider!"
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;