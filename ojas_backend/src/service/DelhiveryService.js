const axios = require('axios');
const Setting = require('../model/Setting');

class DelhiveryService {
    static async getHeaders() {
        let setting;
        try {
            setting = await Setting.findOne();
        } catch (e) {
            console.error("[DelhiveryService] Error fetching settings:", e.message);
        }
        
        const token = setting?.delhiveryToken || process.env.DELHIVERY_TOKEN || process.env.DELHIVERY_API_TOKEN || process.env.DELHI_VERY_TOKEN;
        if (!token) {
            console.error("[DelhiveryService] ERROR: No Delhivery token found in environment or database!");
        }
        return {
            "Content-Type": "application/json",
            "Authorization": `Token ${token}`
        };
    }

    static getApiUrl() {
        return process.env.DELHIVERY_API_URL || 'https://track.delhivery.com';
    }
    /**
     * Create or Update a Warehouse (Pickup Location) in Delhivery
     */
    static async syncWarehouse(vendor) {
        try {
            console.log(`[DelhiveryService] Syncing warehouse for Vendor: ${vendor.businessName}`);

            const warehouseName = `WH_${vendor._id.toString().slice(-10)}`;
            const payload = {
                name: warehouseName,
                email: vendor.user?.email || "vendor@ojas.com",
                phone: vendor.documents?.phone || vendor.user?.mobile || "9999999999",
                address: vendor.address?.street || "No address",
                city: vendor.address?.city || "City",
                state: vendor.address?.state || "State",
                pin: vendor.address?.zipCode || "110001",
                country: "India",
                return_address: vendor.address?.street || "No address",
                return_pin: vendor.address?.zipCode || "110001",
                return_city: vendor.address?.city || "City",
                return_state: vendor.address?.state || "State",
                return_country: "India"
            };

            // Remove spaces from phone
            payload.phone = payload.phone.toString().replace(/\s/g, '').slice(-10);

            const response = await axios.post(
                `${this.getApiUrl()}/api/backend/clientwarehouse/create/`,
                payload,
                {
                    headers: await this.getHeaders()
                }
            );

            console.log("[DelhiveryService] API Response:", JSON.stringify(response.data));

            return {
                success: true,
                warehouseName: warehouseName,
                responseData: response.data
            };

        } catch (error) {
            console.error("[DelhiveryService] Warehouse Sync Error:", error.response?.data || error.message);
            
            const errorMsg = JSON.stringify(error.response?.data || "");
            if (errorMsg.toLowerCase().includes("already exists")) {
                return {
                    success: true,
                    warehouseName: `WH_${vendor._id.toString().slice(-10)}`,
                    responseData: error.response?.data
                };
            }

            return {
                success: false,
                message: error.message,
                error: error.response?.data
            };
        }
    }

    /**
     * Create Shipment (Order) in Delhivery
     */
    static async createShipment(shipmentData, warehouseName) {
        try {
            const payload = {
                shipments: Array.isArray(shipmentData) ? shipmentData : [shipmentData],
                pickup_location: {
                    name: warehouseName
                }
            };

            const headers = await this.getHeaders();
            delete headers["Content-Type"]; // Remove JSON content type

            // URL-encode data parameter so that special characters, ampersands (&),
            // and quotes in addresses or product names don't break x-www-form-urlencoded parsing
            const postData = `format=json&data=${encodeURIComponent(JSON.stringify(payload))}`;

            const response = await axios.post(
                `${this.getApiUrl()}/api/cmu/create.json`,
                postData,
                {
                    headers: {
                        ...headers,
                        "Content-Type": "application/x-www-form-urlencoded"
                    }
                }
            );

            return response.data;
        } catch (error) {
            console.error("[DelhiveryService] Shipment Creation Error:", error.response?.data || error.message);
            throw error;
        }
    }

    /**
     * Schedule Pickup Request with Delhivery Logistics
     */
    static async schedulePickup({ pickupLocation, pickupDate, pickupTime, count }) {
        try {
            console.log(`[DelhiveryService] Scheduling pickup at location ${pickupLocation}...`);
            const payload = {
                pickup_location: pickupLocation,
                pickup_date: pickupDate || new Date().toISOString().split('T')[0],
                pickup_time: pickupTime || "14:00:00",
                expected_package_count: count || 1
            };

            const response = await axios.post(
                `${this.getApiUrl()}/fm/request/create/`,
                payload,
                {
                    headers: await this.getHeaders()
                }
            );

            console.log("[DelhiveryService] Schedule Pickup API Response:", JSON.stringify(response.data));
            return response.data;
        } catch (error) {
            console.error("[DelhiveryService] Schedule Pickup Error:", error.response?.data || error.message);
            return { success: false, error: error.response?.data || error.message };
        }
    }

    /**
     * Track Shipment status using AWB (Waybill)
     */
    static async trackShipment(awb) {
        try {
            const response = await axios.get(
                `${this.getApiUrl()}/api/v1/packages/json/?waybill=${awb}`,
                {
                    headers: await this.getHeaders()
                }
            );
            return response.data;
        } catch (error) {
            console.error("[DelhiveryService] Tracking Error:", error.response?.data || error.message);
            throw error;
        }
    }

    /**
     * Get Shipping Label PDF URL from Delhivery
     */
    static async getLabelUrl(awb, size = 'A6') {
        try {
            const headers = await this.getHeaders();
            const response = await axios.get(
                `${this.getApiUrl()}/api/v2/get-label-urls/${size}/${awb}`,
                { headers }
            );
            return response.data;
        } catch (error) {
            console.error("[DelhiveryService] Get Label URL Error:", error.response?.data || error.message);
            throw error;
        }
    }

    /**
     * Fetch a list of waybills in bulk from Delhivery
     */
    static async fetchWaybills(count) {
        try {
            const Setting = require('../model/Setting');
            const setting = await Setting.findOne();
            const token = setting?.delhiveryToken || process.env.DELHIVERY_TOKEN || process.env.DELHIVERY_API_TOKEN || process.env.DELHI_VERY_TOKEN;
            
            const response = await axios.get(
                `${this.getApiUrl()}/waybill/api/bulk/json/?count=${count}&token=${token}`,
                {
                    headers: {
                        "Accept": "application/json"
                    }
                }
            );
            
            console.log("[DelhiveryService] Bulk Waybills Response:", response.data);
            
            let waybillList = [];
            if (typeof response.data === 'string') {
                waybillList = response.data.split(',').map(w => w.trim()).filter(Boolean);
            } else if (response.data && Array.isArray(response.data.waybill_list)) {
                waybillList = response.data.waybill_list;
            } else if (response.data && Array.isArray(response.data.waybills)) {
                waybillList = response.data.waybills;
            } else {
                const text = String(response.data);
                waybillList = text.split(',').map(w => w.trim()).filter(Boolean);
            }
            
            return waybillList;
        } catch (error) {
            console.error("[DelhiveryService] Fetch Waybills Error:", error.response?.data || error.message);
            throw new Error(`Failed to fetch waybills from Delhivery: ${error.response?.data || error.message}`);
        }
    }
}

module.exports = DelhiveryService;
