const Order = require("../model/Order");
const User = require("../model/user");
const Product = require("../model/Product");
const Admin = require("../model/Admin");
const Vendor = require("../model/Vendor");
const { calculateProductPricing } = require("../utils/pricing.js");

// Create Order (Checkout)
exports.createOrder = async (req, res) => {
    try {
        const userId = req.user.id;
        const { shippingAddress, paymentMethod } = req.body; // paymentMethod: 'COD' or 'ONLINE'
        const gstNumber = req.body.gstNumber || shippingAddress?.gstNumber;
        const panNumber = req.body.panNumber || shippingAddress?.panNumber;
        const io = req.app.get("io");

        if (gstNumber) {
            const gstRegex = /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/;
            if (!gstRegex.test(gstNumber.toUpperCase())) {
                return res.status(400).json({ success: false, message: "Invalid GST format (e.g. 22AAAAA0000A1Z5)" });
            }
        }

        if (panNumber) {
            const panRegex = /^[A-Z]{5}[0-9]{4}[A-Z]{1}$/;
            if (!panRegex.test(panNumber.toUpperCase())) {
                return res.status(400).json({ success: false, message: "Invalid PAN format (e.g. ABCDE1234F)" });
            }
        }

        if (!paymentMethod) {
            return res.status(400).json({ success: false, message: "Payment method is required." });
        }

        console.log(`[OrderController] Checkout START for User ID: ${userId} via ${paymentMethod}`);

        // 1. Resolve Buyer
        let buyer = await User.findById(userId).populate({
            path: 'cart.product',
            model: 'Product'
        });

        if (!buyer) {
            buyer = await Admin.findById(userId).populate({
                path: 'cart.product',
                model: 'Product'
            });
        }

        if (!buyer) {
            return res.status(404).json({ success: false, message: "User not found." });
        }

        // 2. Identify and group products by vendor
        const cartItems = buyer.cart || [];
        if (cartItems.length === 0) {
            return res.status(400).json({ success: false, message: "Your cart is empty." });
        }

        const vendorGroups = {};
        let totalCartAmount = 0;
        let productNames = [];

        for (const item of cartItems) {
            if (!item || !item.product) continue;

            const product = item.product;
            const vendorId = product.user ? product.user.toString() : null;

            if (!vendorId) continue;

            if (!vendorGroups[vendorId]) {
                vendorGroups[vendorId] = [];
            }

            let markupAmount = 0;
            let resellerId = null;
            let resellerCode = null;

            if (item.referralCode) {
                const ResellerProduct = require("../model/ResellerProduct.js");
                const rp = await ResellerProduct.findOne({ referralCode: item.referralCode, product: product._id });
                if (rp) {
                    markupAmount = rp.markupAmount || 0;
                    resellerId = rp.Reseller;
                    resellerCode = rp.referralCode;
                }
            }

            let selectedVariation = null;
            let basePrice = (product.discountPrice > 0) ? product.discountPrice : product.price;
            let variationImage = null;

            if (item.variationId && product.variations && product.variations.length > 0) {
                const found = product.variations.find(v => v._id?.toString() === item.variationId || v.id?.toString() === item.variationId);
                if (found) {
                    selectedVariation = typeof found.toObject === "function" ? found.toObject() : { ...found };
                    basePrice = found.price;
                    variationImage = found.image;
                }
            }

            const vendor = await Vendor.findOne({ user: vendorId });
            const commissionPercent = vendor ? (vendor.commissionRate || 10) : 10;
            const gstPercent = product.gst || 0;

            const pricing = calculateProductPricing(basePrice, commissionPercent, gstPercent);

            const quantity = Number(item.quantity || 1);
            const lineTotal = (pricing.finalCartPrice + markupAmount) * quantity;
            totalCartAmount += lineTotal;
            productNames.push(product.name);

            vendorGroups[vendorId].push({
                product: product._id,
                name: product.name,
                quantity: quantity,
                price: pricing.sellingPrice + markupAmount, // Display price
                originalPrice: pricing.originalPrice,
                commissionPercent: pricing.commissionPercent,
                commissionAmount: pricing.commissionAmount,
                sellingPrice: pricing.sellingPrice + markupAmount,
                gstPercent: pricing.gstPercent,
                gstAmount: pricing.gstAmount,
                finalPrice: pricing.finalCartPrice + markupAmount,
                image: variationImage || product.image || "",
                markupAmount: markupAmount,
                resellerId: resellerId,
                resellerCode: resellerCode,
                variationId: item.variationId || undefined,
                variation: selectedVariation || undefined
            });
        }

        const vendorIds = Object.keys(vendorGroups);
        if (vendorIds.length === 0) {
            return res.status(400).json({ success: false, message: "Could not resolve sellers." });
        }

        // 2b. Atomic Stock Check and Deduction
        const deductedProducts = [];
        try {
            for (const item of cartItems) {
                if (!item || !item.product) continue;
                const product = item.product;
                const quantity = Number(item.quantity || 1);

                let updatedProduct = null;
                if (item.variationId && product.variations && product.variations.length > 0) {
                    const varObj = product.variations.find(v => v._id?.toString() === item.variationId || v.id?.toString() === item.variationId);
                    const varTitle = varObj?.title ? ` (${varObj.title})` : "";
                    
                    updatedProduct = await Product.findOneAndUpdate(
                        {
                            _id: product._id,
                            stock: { $gte: quantity },
                            variations: {
                                $elemMatch: {
                                    _id: item.variationId,
                                    stock: { $gte: quantity }
                                }
                            }
                        },
                        {
                            $inc: {
                                stock: -quantity,
                                "variations.$.stock": -quantity
                            }
                        },
                        { returnDocument: 'after' }
                    );

                    if (!updatedProduct) {
                        throw new Error(`Product "${product.name}"${varTitle} is out of stock or does not have enough stock available.`);
                    }

                    deductedProducts.push({ product: product._id, variationId: item.variationId, quantity: quantity });
                } else {
                    updatedProduct = await Product.findOneAndUpdate(
                        { _id: product._id, stock: { $gte: quantity } },
                        { $inc: { stock: -quantity } },
                        { returnDocument: 'after' }
                    );

                    if (!updatedProduct) {
                        throw new Error(`Product "${product.name}" is out of stock or does not have enough stock available.`);
                    }

                    deductedProducts.push({ product: product._id, quantity: quantity });
                }
            }
        } catch (stockError) {
            // Rollback already deducted stock
            for (const dp of deductedProducts) {
                if (dp.variationId) {
                    await Product.findOneAndUpdate(
                        { _id: dp.product, "variations._id": dp.variationId },
                        { $inc: { stock: dp.quantity, "variations.$.stock": dp.quantity } }
                    );
                } else {
                    await Product.findByIdAndUpdate(dp.product, { $inc: { stock: dp.quantity } });
                }
            }
            return res.status(400).json({ success: false, message: stockError.message });
        }

        // 3. Generate orders
        const createdOrders = [];
        const txnid = paymentMethod === "ONLINE" ? "TXN" + Date.now() + Math.floor(Math.random() * 1000) : null;
        const addrObj = shippingAddress || {};
        const finalShipping = {
            name: addrObj.name || buyer.name || "Customer",
            phone: addrObj.phone || addrObj.mobile || buyer.mobile || "",
            buildingName: addrObj.buildingName || "",
            street: addrObj.street || "",
            area: addrObj.area || "",
            landmark: addrObj.landmark || "",
            city: addrObj.city || "No city",
            state: addrObj.state || "No state",
            zipCode: addrObj.zipCode || "0000"
        };

        for (const vId of vendorIds) {
            const items = vendorGroups[vId];
            const subtotal = Number((items.reduce((sum, i) => sum + (i.sellingPrice * i.quantity), 0)).toFixed(2));
            const totalGst = Number((items.reduce((sum, i) => sum + (i.gstAmount * i.quantity), 0)).toFixed(2));
            const amount = Number((items.reduce((sum, i) => sum + (i.finalPrice * i.quantity), 0)).toFixed(2));

            let orderResellerId = null;
            let orderResellerCode = null;
            let totalResellerCommission = 0;

            for (const i of items) {
                if (i.resellerId) {
                    orderResellerId = i.resellerId;
                    orderResellerCode = i.resellerCode;
                    totalResellerCommission += (i.markupAmount * i.quantity);
                }
            }

            const hasGst = gstNumber && gstNumber.trim().length > 0;
            const newOrder = new Order({
                user: userId,
                vendor: vId,
                items: items,
                subtotal: subtotal,
                totalGst: totalGst,
                totalAmount: amount,
                shippingAddress: finalShipping,
                status: "CREATED",
                paymentMethod: paymentMethod,
                paymentStatus: paymentMethod === "COD" ? "COD_PENDING" : "PENDING",
                transactionId: txnid,
                gstNumber: gstNumber || undefined,
                panNumber: panNumber || undefined,
                isBusinessPurchase: hasGst ? true : false,
                invoiceType: hasGst ? "TAX_INVOICE" : "RETAIL",
                resellerId: orderResellerId || undefined,
                resellerCode: orderResellerCode || undefined,
                commissionAmount: totalResellerCommission > 0 ? totalResellerCommission : undefined,
                commissionStatus: totalResellerCommission > 0 ? "pending" : undefined
            });

            await newOrder.save();
            createdOrders.push(newOrder);

            // Notify Vendor for COD orders immediately
            if (paymentMethod === "COD") {
                if (io) {
                    io.emit(`newOrder_${vId}`, {
                        message: "🔔 You have a new COD order!",
                        orderId: newOrder.orderId,
                        amount: amount
                    });
                }

                // Send Emails (Admin, Vendor, User)
                const emailService = require("../service/emailService");
                emailService.sendOrderEmails(newOrder._id).catch(err => console.error("Email trigger failed:", err));

                // Send WhatsApp Order Confirmation to Customer
                const WhatsAppService = require("../service/WhatsAppService");
                WhatsAppService.sendOrderPlacedMessage(newOrder._id).catch(err => console.error("[WhatsApp] Order confirmation failed:", err));
            }
        }

        // Check low stock and notify clients for all successfully ordered products
        for (const dp of deductedProducts) {
            try {
                const product = await Product.findById(dp.product);
                if (product) {
                    checkLowStockAndNotify(product);
                    if (io) {
                        io.emit("admin_data_updated", {
                            type: "product",
                            action: "update",
                            data: product
                        });
                    }
                }
            } catch (err) {
                console.error(`[LowStockAlert] Error in check:`, err.message);
            }
        }
        // 4. Clear cart if COD (If ONLINE, clear after successful payment verification)
        if (paymentMethod === "COD") {
            await User.findByIdAndUpdate(userId, { $set: { cart: [] } });
            await Admin.findByIdAndUpdate(userId, { $set: { cart: [] } });
        }

        // 5. Handle Cashfree Payload Generation for ONLINE
        let paymentPayload = null;
        if (paymentMethod === "ONLINE") {
            const Payment = require("../model/Payment");
            const axios = require("axios");

            const isProd = process.env.CASHFREE_ENV === "production";
            const cfUrl = isProd ? "https://api.cashfree.com/pg/orders" : "https://sandbox.cashfree.com/pg/orders";

            const headers = {
                "x-api-version": "2023-08-01",
                "x-client-id": process.env.CASHFREE_APP_ID,
                "x-client-secret": process.env.CASHFREE_SECRET_KEY,
                "Content-Type": "application/json",
                "Accept": "application/json"
            };

            let cleanPhone = (buyer.mobile || "9999999999").replace(/\D/g, '');
            if (cleanPhone.length > 10) {
                cleanPhone = cleanPhone.substring(cleanPhone.length - 10);
            }
            if (cleanPhone.length < 10) {
                cleanPhone = "9999999999";
            }

            let cleanEmail = buyer.email || "customer@example.com";
            if (!cleanEmail.includes("@")) {
                cleanEmail = "customer@example.com";
            }

            let cleanName = buyer.name || "Customer";

            const productInfo = productNames.join(", ").substring(0, 100);
            let origin = req.headers.referer || req.headers.origin || "https://mycollectionsforyou.com";

            const roundedTotalAmount = Number(totalCartAmount.toFixed(2));

            const data = {
                order_id: txnid,
                order_amount: roundedTotalAmount,
                order_currency: "INR",
                customer_details: {
                    customer_id: buyer._id ? buyer._id.toString() : "CUST_" + Date.now(),
                    customer_name: cleanName,
                    customer_email: cleanEmail,
                    customer_phone: cleanPhone
                },
                order_meta: {
                    return_url: `${process.env.BACKEND_URL}/api/payment/cashfree-verify-redirect?order_id={order_id}&origin=${encodeURIComponent(origin)}`
                }
            };

            let cfOrder;
            try {
                const cfResponse = await axios.post(cfUrl, data, { headers });
                cfOrder = cfResponse.data;
                console.log("[Cashfree] Environment:", isProd ? "production" : "sandbox");
                console.log("[Cashfree] Creating order:", txnid);
                console.log("[Cashfree] Order status:", cfOrder.order_status);
                console.log(
                    "[Cashfree] Session received:",
                    !!cfOrder.payment_session_id,
                    "length:",
                    cfOrder.payment_session_id?.length
                );
            } catch (err) {
                console.error("Cashfree Order Initialization Error:", err.response ? err.response.data : err.message);
                throw new Error("Failed to initialize payment with Cashfree: " + (err.response ? JSON.stringify(err.response.data) : err.message));
            }

            // Create Payment record for tracking
            const paymentRecord = new Payment({
                orderId: createdOrders.map(o => o._id).join(","),
                transactionId: txnid,
                amount: roundedTotalAmount,
                status: "PENDING",
                gateway: "Cashfree",
                paymentSessionId: cfOrder.payment_session_id
            });
            await paymentRecord.save();

            paymentPayload = {
                gateway: "Cashfree",
                txnid: txnid,
                amount: roundedTotalAmount.toString(),
                payment_session_id: cfOrder.payment_session_id,
                environment: isProd ? "production" : "sandbox",
                email: buyer.email,
                phone: buyer.mobile || ""
            };
        }

        return res.status(201).json({
            success: true,
            message: paymentMethod === "COD" ? "Order placed successfully!" : "Order created. Proceed to payment.",
            orders: createdOrders,
            paymentPayload: paymentPayload
        });

    } catch (error) {
        console.error("[OrderController] Checkout FATAL ERROR:", error);
        return res.status(500).json({
            success: false,
            message: "Internal server error during checkout.",
            error: error.message
        });
    }
};

// Get User's Orders
exports.getUserOrders = async (req, res) => {
    try {
        const userId = req.user.id;
        const orders = await Order.find({
            user: userId,
            $or: [
                { paymentMethod: { $ne: "ONLINE" } },
                { paymentStatus: { $ne: "PENDING" } }
            ]
        }).sort({ createdAt: -1 });
        res.status(200).json({ success: true, orders });
    } catch (error) {
        res.status(500).json({ message: error.message });
    }
};

// Get Vendor's Orders
exports.getVendorOrders = async (req, res) => {
    try {
        const vendorId = req.user.id;
        const orders = await Order.find({
            vendor: vendorId,
            $or: [
                { paymentMethod: { $ne: "ONLINE" } },
                { paymentStatus: { $ne: "PENDING" } }
            ]
        })
            .populate({
                path: "user",
                select: "name email mobile"
            })
            .populate({
                path: "vendor",
                populate: { path: "vendorProfile" }
            })
            .populate("items.product")
            .sort({ createdAt: -1 });
        res.status(200).json({ success: true, orders });
    } catch (error) {
        res.status(500).json({ message: error.message });
    }
};

// Update Order Status (for Vendor or Admin)
exports.updateOrderStatus = async (req, res) => {
    try {
        const updaterId = (req.user || req.admin).id;
        const isAdmin = !!req.admin;
        const { orderId, status, reason, cancelReason } = req.body;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ message: "Order not found" });
        }

        // Authorization: Admin can update any order. Vendors can only update their own orders.
        if (!isAdmin && order.vendor.toString() !== updaterId) {
            return res.status(403).json({ message: "Not authorized to update this order" });
        }

        const oldStatus = order.status;
        const upperStatus = typeof status === 'string' ? status.toUpperCase() : status;

        const validStatuses = [
            "CREATED", "PAYMENT_PENDING", "PAID", "PROCESSING", 
            "READY_TO_DISPATCH", "SHIPPED", "OUT_FOR_DELIVERY", 
            "DELIVERED", "CANCELLED", "REJECTED", "ESCALATED"
        ];
        if (!validStatuses.includes(upperStatus)) {
            return res.status(400).json({ success: false, message: `Invalid status: ${status}` });
        }

        // If order is already cancelled or rejected, prevent re-cancelling
        if ((oldStatus === "CANCELLED" || oldStatus === "REJECTED") && (upperStatus === "CANCELLED" || upperStatus === "REJECTED")) {
            return res.status(400).json({
                success: false,
                message: `Order is already ${oldStatus.toLowerCase()}.`
            });
        }

        // Prevent vendors from updating status if already DELIVERED
        if (oldStatus === "DELIVERED" && !isAdmin) {
            return res.status(400).json({
                success: false,
                message: "Cannot change status of an order that is already delivered."
            });
        }

        // If admin cancels/rejects an already DELIVERED order, revert vendor wallet & earnings
        if (oldStatus === "DELIVERED" && (upperStatus === "CANCELLED" || upperStatus === "REJECTED")) {
            const vendor = await Vendor.findOne({ user: order.vendor });
            if (vendor && order.vendorEarning) {
                vendor.walletBalance = Math.max(0, (vendor.walletBalance || 0) - order.vendorEarning);
                vendor.totalEarnings = Math.max(0, (vendor.totalEarnings || 0) - (order.totalAmount || 0));
                await vendor.save();
            }
        }

        order.status = upperStatus;

        // Handling Cancellation or Rejection (by Admin or Vendor)
        if (upperStatus === "CANCELLED" || upperStatus === "REJECTED") {
            const effectiveReason = reason || cancelReason || (upperStatus === "REJECTED" ? "Rejected by Admin" : "Cancelled by Admin");
            order.cancelReason = effectiveReason;
            order.cancelledBy = isAdmin ? "ADMIN" : "VENDOR";
            order.cancelledAt = new Date();

            // 1. Restock products & variations
            if (order.items && order.items.length > 0) {
                for (const item of order.items) {
                    const pId = item.product?._id || item.product;
                    const qty = Number(item.quantity || 1);
                    if (pId) {
                        await Product.findByIdAndUpdate(pId, { $inc: { stock: qty } });
                        if (item.variationId) {
                            await Product.updateOne(
                                { _id: pId, "variations._id": item.variationId },
                                { $inc: { "variations.$.stock": qty } }
                            ).catch(() => {});
                        }
                    }
                }
            }

            // 2. Cancel reseller commission if any
            order.commissionStatus = "cancelled";

            // 3. Update payment status
            if (order.paymentMethod === "ONLINE" && order.paymentStatus === "SUCCESS") {
                order.paymentStatus = "REFUNDED";
            } else {
                order.paymentStatus = "CANCELLED";
            }
        }

        // OTP Generation when status transitions to OUT_FOR_DELIVERY
        if (upperStatus === "OUT_FOR_DELIVERY" && oldStatus !== "OUT_FOR_DELIVERY") {
            const otpCode = Math.floor(100000 + Math.random() * 900000).toString(); // 6-digit OTP
            order.deliveryOtp = otpCode;
            order.deliveryOtpExpires = new Date(Date.now() + 24 * 60 * 60 * 1000); // 24 hours expiry
            console.log(`[OrderController] OTP generated for Order ${order.orderId}: ${otpCode}`);
        }

        // If status changed to 'DELIVERED', process wallet and commission
        if (upperStatus === "DELIVERED" && oldStatus !== "DELIVERED") {
            const vendor = await Vendor.findOne({ user: order.vendor });
            if (vendor) {
                let commissionRate = vendor.commissionRate;

                // Fetch global default if vendor commission is not set or we want to use global
                const Setting = require("../model/Setting");
                const settings = await Setting.findOne();
                const defaultCommission = settings ? settings.defaultCommission : 10;

                if (commissionRate === undefined || commissionRate === null) {
                    commissionRate = defaultCommission;
                }

                // Vendor Earning is total amount minus platform commission (calculated on total amount)
                const platformCommission = Number(((order.totalAmount * commissionRate) / 100).toFixed(2));
                const vendorEarning = Number((order.totalAmount - platformCommission).toFixed(2));

                order.commission = platformCommission;
                order.vendorEarning = vendorEarning;
                order.deliveredAt = new Date();
                order.confirmationExpiryTime = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000); // 2 days deadline
                order.returnWindowExpiry = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000); // 2 days return window

                vendor.walletBalance += vendorEarning;
                vendor.totalEarnings += order.totalAmount;
                await vendor.save();
            }
        }

        await order.save();

        // Trigger WhatsApp Order Status Update to customer
        const WhatsAppService = require("../service/WhatsAppService");
        WhatsAppService.sendOrderStatusUpdateMessage(order, upperStatus).catch(err => console.error("[WhatsApp] Status update failed:", err));

        res.status(200).json({ success: true, message: `Order status updated to ${upperStatus}`, order });
    } catch (error) {
        res.status(500).json({ message: error.message });
    }
};

// Cancel Order endpoint
exports.cancelOrder = async (req, res) => {
    req.body.status = req.body.status || "CANCELLED";
    return exports.updateOrderStatus(req, res);
};

// Reject Order endpoint
exports.rejectOrder = async (req, res) => {
    req.body.status = "REJECTED";
    return exports.updateOrderStatus(req, res);
};

// Get All Orders (for Admin)
exports.getAllOrders = async (req, res) => {
    try {
        const orders = await Order.find({
            $or: [
                { paymentMethod: { $ne: "ONLINE" } },
                { paymentStatus: { $ne: "PENDING" } }
            ]
        })
            .populate({
                path: "user",
                select: "name email mobile"
            })
            .populate({
                path: "vendor",
                populate: { path: "vendorProfile" }
            })
            .populate("items.product")
            .sort({ createdAt: -1 });
        res.status(200).json({ success: true, orders });
    } catch (error) {
        res.status(500).json({ message: error.message });
    }
};

// Update Order Tracking Info (for Vendor/Admin)
exports.updateOrderTracking = async (req, res) => {
    try {
        const { orderId, awb, courierPartner, trackingUrl } = req.body;
        const updaterId = (req.user || req.admin).id;
        const isAdmin = !!req.admin;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        // Authorization: Admin or the specific Vendor of the order
        if (!isAdmin && order.vendor.toString() !== updaterId) {
            return res.status(403).json({ success: false, message: "Not authorized to update this order" });
        }

        order.awb = awb;
        order.courierPartner = courierPartner || "Delhivery";
        order.trackingUrl = trackingUrl;

        await order.save();

        res.status(200).json({
            success: true,
            message: "Tracking information updated successfully",
            order
        });
    } catch (error) {
        console.error("Update tracking error:", error.message);
        res.status(500).json({ success: false, message: error.message });
    }
};

// Verify Delivery OTP to deliver order
exports.verifyDeliveryOtp = async (req, res) => {
    try {
        const { orderId, otp } = req.body;

        if (!orderId || !otp) {
            return res.status(400).json({ success: false, message: "Order ID and OTP are required." });
        }

        const order = await Order.findOne({ $or: [{ _id: mongoose.Types.ObjectId.isValid(orderId) ? orderId : undefined }, { orderId: orderId }].filter(Boolean) });
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found." });
        }

        if (order.status === "DELIVERED") {
            return res.status(400).json({ success: false, message: "Order is already delivered." });
        }

        if (order.status !== "OUT_FOR_DELIVERY") {
            return res.status(400).json({ success: false, message: "Order is not out for delivery yet." });
        }

        if (!order.deliveryOtp || order.deliveryOtp !== otp) {
            return res.status(400).json({ success: false, message: "Invalid delivery OTP." });
        }

        if (order.deliveryOtpExpires && new Date() > order.deliveryOtpExpires) {
            return res.status(400).json({ success: false, message: "Delivery OTP has expired. Please resend it." });
        }

        // OTP matches and is valid! Update status to DELIVERED
        const oldStatus = order.status;
        order.status = "DELIVERED";

        // Wallet, commission, stock logic (replicated from updateOrderStatus)
        const vendor = await Vendor.findOne({ user: order.vendor });
        if (vendor) {
            let commissionRate = vendor.commissionRate;
            const Setting = require("../model/Setting");
            const settings = await Setting.findOne();
            const defaultCommission = settings ? settings.defaultCommission : 10;

            if (commissionRate === undefined || commissionRate === null) {
                commissionRate = defaultCommission;
            }

            const platformCommission = Number(((order.totalAmount * commissionRate) / 100).toFixed(2));
            const vendorEarning = Number((order.totalAmount - platformCommission).toFixed(2));

            order.commission = platformCommission;
            order.vendorEarning = vendorEarning;
            order.deliveredAt = new Date();
            order.confirmationExpiryTime = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000); // 2 days deadline
            order.returnWindowExpiry = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000); // 2 days return window

            vendor.walletBalance += vendorEarning;
            vendor.totalEarnings += order.totalAmount;
            await vendor.save();
        }

        await order.save();

        // Send WhatsApp Delivered Notification
        const WhatsAppService = require("../service/WhatsAppService");
        WhatsAppService.sendOrderStatusUpdateMessage(order, "DELIVERED").catch(err => console.error("[WhatsApp] Delivered update failed:", err));

        // Note: Product stock is now deducted upon order placement (checkout) rather than on delivery.

        // Notify vendor/users
        if (io) {
            io.emit(`orderUpdate_${order._id}`, { status: "DELIVERED" });
        }

        return res.status(200).json({ success: true, message: "Order delivered successfully!", order });
    } catch (error) {
        console.error("Verify OTP error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Resend Delivery OTP
exports.resendDeliveryOtp = async (req, res) => {
    try {
        const { orderId } = req.body;

        if (!orderId) {
            return res.status(400).json({ success: false, message: "Order ID is required." });
        }

        const order = await Order.findOne({ $or: [{ _id: mongoose.Types.ObjectId.isValid(orderId) ? orderId : undefined }, { orderId: orderId }].filter(Boolean) });
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found." });
        }

        if (order.status !== "OUT_FOR_DELIVERY") {
            return res.status(400).json({ success: false, message: "Order is not out for delivery yet." });
        }

        const otpCode = Math.floor(100000 + Math.random() * 900000).toString();
        order.deliveryOtp = otpCode;
        order.deliveryOtpExpires = new Date(Date.now() + 24 * 60 * 60 * 1000); // Reset for another 24 hours

        await order.save();

        console.log(`[OrderController] OTP resent for Order ${order.orderId}: ${otpCode}`);

        // Send WhatsApp OTP Notification
        const WhatsAppService = require("../service/WhatsAppService");
        WhatsAppService.sendDeliveryOtpMessage(order, otpCode).catch(err => console.error("[WhatsApp] Resend OTP failed:", err));

        return res.status(200).json({ success: true, message: "OTP resent successfully!", deliveryOtp: otpCode });
    } catch (error) {
        console.error("Resend OTP error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Vendor confirms delivery
exports.confirmDelivery = async (req, res) => {
    try {
        const vendorId = req.user.id;
        const { orderId } = req.body;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        if (order.vendor.toString() !== vendorId) {
            return res.status(403).json({ success: false, message: "Not authorized to confirm delivery for this order" });
        }

        if (order.status !== "DELIVERED") {
            return res.status(400).json({ success: false, message: "Order status must be DELIVERED to confirm." });
        }

        order.deliveryConfirmedByVendor = true;
        order.deliveryConfirmedAt = new Date();

        await order.save();

        const io = req.app.get("io");
        if (io) {
            io.emit(`orderUpdate_${order._id}`, { status: order.status, deliveryConfirmedByVendor: true });
        }

        return res.status(200).json({ success: true, message: "Delivery confirmed successfully by vendor!", order });
    } catch (error) {
        console.error("Confirm delivery error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Vendor submits pickup details
exports.submitPickupDetails = async (req, res) => {
    try {
        const vendorId = req.user.id;
        const { orderId, weight, weightUnit, length, width, height, dimensionsUnit, numberOfParcels, shippingPhoto, dimensionsList } = req.body;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        if (order.vendor.toString() !== vendorId) {
            return res.status(403).json({ success: false, message: "Not authorized to submit pickup details for this order" });
        }

        if (order.status !== "PROCESSING") {
            return res.status(400).json({ success: false, message: "Order must be accepted (status: PROCESSING) before submitting pickup details." });
        }

        if (!shippingPhoto || typeof shippingPhoto !== "string" || !shippingPhoto.startsWith("http")) {
            return res.status(400).json({ success: false, message: "Shipping/package photo upload is mandatory before submitting pickup request." });
        }

        const numWeight = parseFloat(weight);
        const numParcels = parseInt(numberOfParcels);

        if (isNaN(numWeight) || numWeight <= 0 || numWeight > 25) {
            return res.status(400).json({ success: false, message: "Parcel weight must be greater than 0 and cannot exceed 25 kg" });
        }
        if (isNaN(numParcels) || numParcels < 1) {
            return res.status(400).json({ success: false, message: "Parcel count must be a number minimum 1" });
        }

        let parsedDimensionsList = [];
        let defaultLength = 0;
        let defaultWidth = 0;
        let defaultHeight = 0;

        if (dimensionsList && Array.isArray(dimensionsList) && dimensionsList.length > 0) {
            for (let i = 0; i < dimensionsList.length; i++) {
                const d = dimensionsList[i];
                const l = parseFloat(d.length);
                const wd = parseFloat(d.width);
                const h = parseFloat(d.height);

                if (isNaN(l) || l <= 0 || isNaN(wd) || wd <= 0 || isNaN(h) || h <= 0) {
                    return res.status(400).json({ success: false, message: `Dimension #${i + 1} must be valid numeric values greater than 0` });
                }

                parsedDimensionsList.push({
                    length: l,
                    width: wd,
                    height: h
                });
            }
            defaultLength = parsedDimensionsList[0].length;
            defaultWidth = parsedDimensionsList[0].width;
            defaultHeight = parsedDimensionsList[0].height;
        } else {
            const numLength = parseFloat(length);
            const numWidth = parseFloat(width);
            const numHeight = parseFloat(height);

            if (isNaN(numLength) || numLength <= 0 || isNaN(numWidth) || numWidth <= 0 || isNaN(numHeight) || numHeight <= 0) {
                return res.status(400).json({ success: false, message: "Dimensions must be valid numeric values greater than 0" });
            }

            parsedDimensionsList.push({
                length: numLength,
                width: numWidth,
                height: numHeight
            });
            defaultLength = numLength;
            defaultWidth = numWidth;
            defaultHeight = numHeight;
        }

        // Save
        order.pickupDetails = {
            weight: numWeight,
            weightUnit: weightUnit || 'kg',
            dimensions: {
                length: defaultLength,
                width: defaultWidth,
                height: defaultHeight
            },
            dimensionsUnit: dimensionsUnit || 'cm',
            dimensionsList: parsedDimensionsList,
            numberOfParcels: numParcels,
            submittedAt: new Date()
        };
        order.shippingPhoto = shippingPhoto;
        order.pickupStatus = "Pickup Requested";

        await order.save();

        // Trigger Notifications
        const emailService = require("../service/emailService");
        emailService.sendPickupDetailsSubmittedEmail(order).catch(err => console.error("Email notify admin of pickup failed:", err));

        const io = req.app.get("io");
        if (io) {
            io.emit("admin_data_updated", { type: "order", action: "pickup_submitted", data: order });
            io.emit(`orderUpdate_${order._id}`, { pickupStatus: "Pickup Requested" });
        }

        return res.status(200).json({ success: true, message: "Pickup details submitted successfully!", order });
    } catch (error) {
        console.error("Submit pickup details error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Admin updates pickup status (e.g. Scheduled, Picked Up)
exports.updatePickupStatus = async (req, res) => {
    try {
        const isAdmin = !!req.admin;
        if (!isAdmin) {
            return res.status(403).json({ success: false, message: "Only administrators can update pickup status." });
        }

        const { orderId, pickupStatus, pickupScheduleDate } = req.body;
        if (!["Pending", "Pickup Requested", "Pickup Scheduled", "Picked Up"].includes(pickupStatus)) {
            return res.status(400).json({ success: false, message: "Invalid pickup status" });
        }

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        const oldStatus = order.pickupStatus;
        order.pickupStatus = pickupStatus;

        if (pickupStatus === "Pickup Scheduled" && oldStatus !== "Pickup Scheduled") {
            order.pickupScheduledAt = new Date();
            if (pickupScheduleDate) {
                order.pickupScheduleDate = new Date(pickupScheduleDate);
            }
        } else if (pickupStatus === "Picked Up" && oldStatus !== "Picked Up") {
            order.pickedUpAt = new Date();
        }

        await order.save();

        const emailService = require("../service/emailService");
        if (pickupStatus === "Pickup Scheduled" && oldStatus !== "Pickup Scheduled") {
            emailService.sendPickupScheduledEmail(order).catch(err => console.error("Email notify vendor scheduled failed:", err));
        }

        const io = req.app.get("io");
        if (io) {
            io.emit(`orderUpdate_${order._id}`, {
                pickupStatus,
                pickupScheduledAt: order.pickupScheduledAt,
                pickedUpAt: order.pickedUpAt
            });
            io.emit(`newOrder_${order.vendor}`, { message: `🔔 Manual Pickup Status updated to: ${pickupStatus}`, orderId: order.orderId });
        }

        return res.status(200).json({ success: true, message: "Pickup status updated successfully by Admin!", order });
    } catch (error) {
        console.error("Update pickup status error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Vendor submits picked up photo when pickup status is Picked Up
exports.submitPickedUpPhoto = async (req, res) => {
    try {
        const vendorId = req.user.id;
        const { orderId, pickedUpPhoto } = req.body;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        if (order.vendor.toString() !== vendorId) {
            return res.status(403).json({ success: false, message: "Not authorized for this order" });
        }

        if (order.pickupStatus !== "Picked Up") {
            return res.status(400).json({ success: false, message: "Order pickup status must be Picked Up to upload verification photo." });
        }

        if (!pickedUpPhoto || typeof pickedUpPhoto !== "string" || !pickedUpPhoto.startsWith("http")) {
            return res.status(400).json({ success: false, message: "Verification photo must be a valid URL" });
        }

        order.pickedUpPhoto = pickedUpPhoto;
        await order.save();

        const io = req.app.get("io");
        if (io) {
            io.emit(`orderUpdate_${order._id}`, { pickedUpPhoto });
            io.emit("admin_data_updated", { type: "order", action: "pickup_photo_submitted", data: order });
        }

        return res.status(200).json({ success: true, message: "Picked up photo submitted successfully by vendor!", order });
    } catch (error) {
        console.error("Submit picked up photo error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Vendor submits dispatch photo when parcel is sent (shipped / out for delivery / processing)
exports.submitDispatchPhoto = async (req, res) => {
    try {
        const vendorId = req.user.id;
        const { orderId, dispatchPhoto } = req.body;

        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }

        if (order.vendor.toString() !== vendorId) {
            return res.status(403).json({ success: false, message: "Not authorized for this order" });
        }

        if (!dispatchPhoto || typeof dispatchPhoto !== "string" || !dispatchPhoto.startsWith("http")) {
            return res.status(400).json({ success: false, message: "Dispatch photo must be a valid URL" });
        }

        order.dispatchPhoto = dispatchPhoto;
        order.status = "SHIPPED";
        await order.save();

        const io = req.app.get("io");
        if (io) {
            io.emit(`orderUpdate_${order._id}`, order);
            io.emit("admin_data_updated", { type: "order", action: "shipped", data: order });
        }

        return res.status(200).json({ success: true, message: "Dispatch photo submitted successfully by vendor!", order });
    } catch (error) {
        console.error("Submit dispatch photo error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Vendor uploads invoice file/photo
exports.uploadVendorInvoice = async (req, res) => {
    try {
        const { orderId, invoiceUrl } = req.body;
        if (!invoiceUrl) {
            return res.status(400).json({ success: false, message: "Invoice URL is required" });
        }
        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }
        order.vendorInvoiceUrl = invoiceUrl;
        await order.save();
        return res.status(200).json({ success: true, message: "Vendor invoice uploaded successfully!", order });
    } catch (error) {
        console.error("Upload vendor invoice error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

// Admin uploads Delhivery challan PDF URL
exports.uploadDelhiveryChallan = async (req, res) => {
    try {
        const { orderId, challanUrl } = req.body;
        if (!challanUrl) {
            return res.status(400).json({ success: false, message: "Challan URL is required" });
        }
        const order = await Order.findById(orderId);
        if (!order) {
            return res.status(404).json({ success: false, message: "Order not found" });
        }
        order.delhiveryChallanUrl = challanUrl;
        await order.save();
        return res.status(200).json({ success: true, message: "Delhivery challan uploaded successfully!", order });
    } catch (error) {
        console.error("Upload Delhivery challan error:", error);
        return res.status(500).json({ success: false, message: "Internal server error: " + error.message });
    }
};

module.exports = {
    createOrder: exports.createOrder,
    getUserOrders: exports.getUserOrders,
    getVendorOrders: exports.getVendorOrders,
    updateOrderStatus: exports.updateOrderStatus,
    cancelOrder: exports.cancelOrder,
    rejectOrder: exports.rejectOrder,
    getAllOrders: exports.getAllOrders,
    updateOrderTracking: exports.updateOrderTracking,
    verifyDeliveryOtp: exports.verifyDeliveryOtp,
    resendDeliveryOtp: exports.resendDeliveryOtp,
    confirmDelivery: exports.confirmDelivery,
    submitPickupDetails: exports.submitPickupDetails,
    updatePickupStatus: exports.updatePickupStatus,
    submitPickedUpPhoto: exports.submitPickedUpPhoto,
    submitDispatchPhoto: exports.submitDispatchPhoto,
    uploadVendorInvoice: exports.uploadVendorInvoice,
    uploadDelhiveryChallan: exports.uploadDelhiveryChallan
};

const checkLowStockAndNotify = async (product) => {
    try {
        if (product.trackQuantity && product.stock <= product.lowStockThreshold) {
            const User = require("../model/user");
            const vendorUser = await User.findById(product.user);
            if (vendorUser && vendorUser.email) {
                const emailService = require("../service/emailService");
                await emailService.sendLowStockAlert(product, vendorUser);
            }
        }
    } catch (err) {
        console.error("[LowStockAlert] Error triggering low stock alert:", err.message);
    }
};
