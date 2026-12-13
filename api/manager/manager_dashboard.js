const express = require("express");
const router = express.Router();
const { queryDb } = require("../../db");

function getDaysUntilExpiry(expiryDate) {
    if (!expiryDate) {
        return null;
    }
    const raw = String(expiryDate).trim();
    const match = raw.match(/^(\d{4})-(\d{2})-(\d{2})/);
    let expDt = null;
    if (match) {
        expDt = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
    } else {
        const parsed = new Date(raw);
        if (!Number.isNaN(parsed.getTime())) {
            expDt = new Date(parsed.getFullYear(), parsed.getMonth(), parsed.getDate());
        }
    }
    if (!expDt || Number.isNaN(expDt.getTime())) {
        return null;
    }

    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    return Math.floor((expDt.getTime() - todayStart.getTime()) / (1000 * 60 * 60 * 24));
}

async function getManagerInfo(email) {
    const cleanEmail = decodeURIComponent(String(email || "")).trim().toLowerCase();
    const uRes = await queryDb(
        "SELECT TOP 1 user_id, full_name, email, phone, city_id FROM dbo.users WHERE LOWER(email) = @email",
        { email: cleanEmail }
    );

    if (uRes.recordset.length === 0) {
        return null;
    }

    const mgr = uRes.recordset[0];
    const cityId = Number(mgr.city_id || 0);
    let cityName = "City";

    if (cityId > 0) {
        const cRes = await queryDb(
            "SELECT TOP 1 name FROM dbo.cities WHERE city_id = @cityId",
            { cityId: cityId }
        );
        if (cRes.recordset.length > 0) {
            cityName = String(cRes.recordset[0].name || "City").trim();
        }
    }

    const whRes = await queryDb(
        "SELECT warehouse_id FROM dbo.warehouses WHERE manager_id = @uid OR city_id = @cityId",
        { uid: Number(mgr.user_id), cityId: cityId }
    );

    const warehouseIds = [];
    for (let i = 0; i < (whRes.recordset || []).length; i++) {
        warehouseIds.push(Number(whRes.recordset[i].warehouse_id));
    }

    return {
        user_id: Number(mgr.user_id),
        full_name: mgr.full_name || "Manager",
        email: mgr.email || cleanEmail,
        phone: mgr.phone || "",
        city_id: cityId,
        city_name: cityName,
        warehouse_ids: warehouseIds
    };
}

router.get("/manager/dashboard/:email", async (req, res) => {
    try {
        const ctx = await getManagerInfo(req.params.email);
        if (!ctx) {
            return res.status(404).json({
                success: false,
                message: "Manager not found."
            });
        }

        const donRes = await queryDb(
            "SELECT donation_id, donor_id, warehouse_id, city_id, pickup_address, status FROM dbo.donations"
        );
        const invRes = await queryDb(
            "SELECT warehouse_id, quantity, expiry_date, status FROM dbo.inventory"
        );
        const ordRes = await queryDb(
            "SELECT order_id, ngo_user_id, ngo_name, warehouse_id, rider_id, medicines_summary, total_quantity, package_count, delivery_address, status FROM dbo.ngo_orders ORDER BY order_id DESC"
        );
        const usersRes = await queryDb(
            "SELECT user_id, full_name, city_id, role_id, approval_status, is_active FROM dbo.users"
        );
        const rolesRes = await queryDb("SELECT role_id, role_name FROM dbo.roles");

        const donations = donRes.recordset || [];
        const inventory = invRes.recordset || [];
        const orders = ordRes.recordset || [];
        const users = usersRes.recordset || [];
        const roles = rolesRes.recordset || [];
        const cityLower = ctx.city_name.toLowerCase();

        let pendingDonationsCount = 0;
        for (let i = 0; i < donations.length; i++) {
            const d = donations[i];
            const hasWh =
                d.warehouse_id !== null &&
                d.warehouse_id !== undefined &&
                Number(d.warehouse_id) > 0;
            let inCity = false;

            if (hasWh) {
                inCity = ctx.warehouse_ids.includes(Number(d.warehouse_id));
            } else {
                let donorCityId = 0;
                for (let u = 0; u < users.length; u++) {
                    if (Number(users[u].user_id) === Number(d.donor_id)) {
                        donorCityId = Number(users[u].city_id || 0);
                        break;
                    }
                }
                const resolvedCityId = Number(d.city_id || donorCityId || 0);
                const addrMatch =
                    cityLower.length > 0 &&
                    String(d.pickup_address || "").toLowerCase().includes(cityLower);
                inCity =
                    (ctx.city_id > 0 && resolvedCityId === ctx.city_id) || addrMatch;
            }

            const st = String(d.status || "").trim().toLowerCase();
            if (inCity && (st === "" || st === "pending")) {
                pendingDonationsCount += 1;
            }
        }

        let unsortedStockQty = 0;
        let sortedStockQty = 0;
        for (let i = 0; i < inventory.length; i++) {
            const inv = inventory[i];
            if (!ctx.warehouse_ids.includes(Number(inv.warehouse_id))) {
                continue;
            }

            const qty = Number(inv.quantity) || 0;
            if (qty <= 0) {
                continue;
            }

            const daysLeft = getDaysUntilExpiry(inv.expiry_date);
            if (daysLeft !== null && daysLeft < 3) {
                continue;
            }

            const st = String(inv.status || "").trim().toLowerCase();
            if (st === "unsorted") {
                unsortedStockQty += qty;
            } else if (st === "sorted" || st === "verified" || st === "available") {
                sortedStockQty += qty;
            }
        }

        const totalWarehouseStock = sortedStockQty + unsortedStockQty;

        const cityOrders = [];
        let pendingOrdersCount = 0;
        for (let i = 0; i < orders.length; i++) {
            const o = orders[i];
            const hasWh =
                o.warehouse_id !== null &&
                o.warehouse_id !== undefined &&
                Number(o.warehouse_id) > 0;
            const belongs = hasWh
                ? ctx.warehouse_ids.includes(Number(o.warehouse_id))
                : cityLower.length > 0 &&
                  String(o.delivery_address || "").toLowerCase().includes(cityLower);

            if (belongs) {
                cityOrders.push(o);
                const st = String(o.status || "").trim().toLowerCase();
                const hasRider =
                    o.rider_id !== null &&
                    o.rider_id !== undefined &&
                    Number(o.rider_id) > 0;
                const needsRider = st === "van_prepared" && !hasRider;

                if (
                    st === "" ||
                    st === "pending" ||
                    st === "pendingdispatch" ||
                    st === "transferredtonearestwarehouse" ||
                    st === "dispatched" ||
                    needsRider
                ) {
                    pendingOrdersCount += 1;
                }
            }
        }

        const staffRoleIds = [];
        for (let i = 0; i < roles.length; i++) {
            const rn = String(roles[i].role_name || "").trim().toLowerCase();
            if (rn === "rider" || rn === "dispatcher" || rn === "sorter") {
                staffRoleIds.push(Number(roles[i].role_id));
            }
        }

        let pendingStaffRequests = 0;
        let activeStaffCount = 0;
        for (let i = 0; i < users.length; i++) {
            const u = users[i];
            const sameCity = ctx.city_id > 0 && Number(u.city_id) === ctx.city_id;
            const isStaff = staffRoleIds.includes(Number(u.role_id));
            const appSt = String(u.approval_status || "").trim().toLowerCase();
            const isAct = u.is_active === 1 || u.is_active === true;

            if (sameCity && isStaff && appSt === "pending") {
                pendingStaffRequests += 1;
            }
            if (sameCity && isStaff && appSt === "approved" && isAct) {
                activeStaffCount += 1;
            }
        }

        const recentOrders = [];
        for (let i = 0; i < cityOrders.length && i < 5; i++) {
            const o = cityOrders[i];
            let ngoName = o.ngo_name || "";
            if (!ngoName && o.ngo_user_id) {
                for (let u = 0; u < users.length; u++) {
                    if (Number(users[u].user_id) === Number(o.ngo_user_id)) {
                        ngoName = users[u].full_name;
                        break;
                    }
                }
            }

            recentOrders.push({
                request_id: o.order_id,
                ngo_name: ngoName || "NGO #" + (o.ngo_user_id || ""),
                medicine_name: o.medicines_summary || "Medicine Request",
                quantity: Number(o.total_quantity || o.package_count || 0),
                status: o.status || "pending"
            });
        }

        return res.status(200).json({
            success: true,
            manager: {
                user_id: ctx.user_id,
                full_name: ctx.full_name,
                email: ctx.email,
                phone: ctx.phone,
                city_id: ctx.city_id,
                city: ctx.city_name
            },
            stats: {
                warehouse_stock: totalWarehouseStock,
                incoming_donor_requests: pendingDonationsCount,
                pending_donations: pendingDonationsCount,
                unsorted_stock: unsortedStockQty,
                sorted_stock: sortedStockQty,
                pending_orders: pendingOrdersCount,
                pending_staff_requests: pendingStaffRequests,
                active_staff: activeStaffCount
            },
            recent_orders: recentOrders
        });
    } catch (err) {
        return res.status(500).json({
            success: false,
            message: err.message
        });
    }
});

module.exports = router;