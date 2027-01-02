package com.envieo.ess

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.telephony.CellSignalStrengthLte
import android.telephony.CellSignalStrengthNr
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.anvieo/device_info"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getNetworkInfo" -> {
                    result.success(getNetworkInfo())
                }
                "getBatteryLevel" -> {
                    val batteryManager = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
                    val level = batteryManager?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) ?: -1
                    result.success(level)
                }
                "getPowerInfo" -> result.success(getPowerInfo())
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun getPowerInfo(): Map<String, Any> {
        val info = mutableMapOf<String, Any>()
        val battery = getSystemService(BatteryManager::class.java)
        val level = battery?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        if (level != null && level in 0..100) info["battery_level"] = level

        val status = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        when (status?.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)) {
            BatteryManager.BATTERY_STATUS_CHARGING -> info["battery_state"] = "charging"
            BatteryManager.BATTERY_STATUS_FULL -> info["battery_state"] = "full"
            BatteryManager.BATTERY_STATUS_DISCHARGING -> info["battery_state"] = "discharging"
            BatteryManager.BATTERY_STATUS_NOT_CHARGING -> info["battery_state"] = "not_charging"
        }
        if (status?.hasExtra(BatteryManager.EXTRA_TEMPERATURE) == true) {
            info["battery_temperature_celsius"] =
                status.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0
        }
        getSystemService(PowerManager::class.java)?.let { power ->
            info["power_save_mode"] = power.isPowerSaveMode
        }
        return info
    }

    @Suppress("DEPRECATION")
    private fun getNetworkInfo(): Map<String, Any?> {
        val info = mutableMapOf<String, Any?>()

        try {
            val batteryManager = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            val batteryLevel = batteryManager?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            if (batteryLevel != null && batteryLevel in 0..100) {
                info["battery_level"] = batteryLevel
            }

            val connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = connectivityManager.activeNetwork
            val capabilities = network?.let { connectivityManager.getNetworkCapabilities(it) }

            if (capabilities != null) {
                info["internet_validated"] = capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
                info["captive_portal"] = capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL)
                info["metered"] = connectivityManager.isActiveNetworkMetered
                when {
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> {
                        info["connection_type"] = "VPN"
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> {
                        info["connection_type"] = "WiFi"
                        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        val wifiInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            capabilities.transportInfo as? WifiInfo ?: wifiManager.connectionInfo
                        } else {
                            wifiManager.connectionInfo
                        }
                        if (wifiInfo != null) {
                            if (wifiInfo.rssi in -126..-1) {
                                info["wifi_rssi"] = wifiInfo.rssi
                                val signalLevel = WifiManager.calculateSignalLevel(wifiInfo.rssi, 5)
                                info["wifi_signal_level"] = signalLevel
                                info["wifi_signal_label"] = listOf(
                                    "Sangat Lemah", "Lemah", "Cukup", "Bagus", "Sangat Bagus"
                                )[signalLevel]
                            }
                            if (wifiInfo.linkSpeed > 0) info["wifi_link_speed"] = wifiInfo.linkSpeed
                            if (wifiInfo.frequency > 0) info["wifi_frequency"] = wifiInfo.frequency

                            val ssid = wifiInfo.ssid.takeUnless { it == "<unknown ssid>" }
                                ?: wifiManager.connectionInfo?.ssid
                            if (ssid != null && ssid != "<unknown ssid>") {
                                info["wifi_ssid"] = ssid.removeSurrounding("\"")
                            }
                            val bssid = wifiInfo.bssid.takeUnless { it == "02:00:00:00:00:00" }
                                ?: wifiManager.connectionInfo?.bssid
                            if (bssid != null && bssid != "02:00:00:00:00:00") info["wifi_bssid"] = bssid
                        }
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> {
                        info["connection_type"] = "Mobile Data"
                        try {
                            val telephonyManager = getSystemService(TelephonyManager::class.java) ?: return info
                            val subscriptionId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                SubscriptionManager.getActiveDataSubscriptionId()
                            } else {
                                SubscriptionManager.getDefaultDataSubscriptionId()
                            }
                            val dataManager = if (subscriptionId >= 0) {
                                telephonyManager.createForSubscriptionId(subscriptionId)
                            } else {
                                telephonyManager
                            }
                            addCellularSignal(info, dataManager)
                            info["carrier_name"] = dataManager.networkOperatorName
                            info["network_type_name"] = getNetworkTypeName(dataManager)
                            info["sim_operator"] = dataManager.simOperatorName
                        } catch (_: RuntimeException) {
                            // Telephony may be unavailable on this device or subscription.
                        }
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> {
                        info["connection_type"] = "Ethernet"
                    }
                    else -> {
                        info["connection_type"] = "Lainnya"
                    }
                }

                // Bandwidth
                val downBandwidth = capabilities.linkDownstreamBandwidthKbps
                val upBandwidth = capabilities.linkUpstreamBandwidthKbps
                if (downBandwidth > 0) {
                    info["downstream_bandwidth"] = downBandwidth
                }
                if (upBandwidth > 0) {
                    info["upstream_bandwidth"] = upBandwidth
                }
            } else {
                info["connection_type"] = "Tidak Ada Koneksi"
            }
        } catch (_: RuntimeException) {
            // Retain fields already read. Flutter can fall back for transport.
        }

        return info
    }

    private fun addCellularSignal(info: MutableMap<String, Any?>, tm: TelephonyManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return
        val signal = tm.signalStrength ?: return
        info["cellular_signal_level"] = signal.level
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return

        // With multiple reported radios, avoid guessing which dBm serves data.
        val cell = signal.cellSignalStrengths.filter { it.dbm in -160..-1 }.singleOrNull() ?: return
        info["cellular_dbm"] = cell.dbm
        info["cellular_signal_metric"] = when (cell) {
            is CellSignalStrengthLte -> "lte_rsrp"
            is CellSignalStrengthNr -> "nr_ss_rsrp"
            else -> "cellular_dbm"
        }
    }

    @Suppress("DEPRECATION")
    private fun getNetworkTypeName(tm: TelephonyManager): String {
        return try {
            when (tm.dataNetworkType) {
                TelephonyManager.NETWORK_TYPE_GPRS,
                TelephonyManager.NETWORK_TYPE_EDGE,
                TelephonyManager.NETWORK_TYPE_CDMA,
                TelephonyManager.NETWORK_TYPE_1xRTT,
                TelephonyManager.NETWORK_TYPE_IDEN -> "2G"

                TelephonyManager.NETWORK_TYPE_UMTS,
                TelephonyManager.NETWORK_TYPE_EVDO_0,
                TelephonyManager.NETWORK_TYPE_EVDO_A,
                TelephonyManager.NETWORK_TYPE_HSDPA,
                TelephonyManager.NETWORK_TYPE_HSUPA,
                TelephonyManager.NETWORK_TYPE_HSPA,
                TelephonyManager.NETWORK_TYPE_EVDO_B,
                TelephonyManager.NETWORK_TYPE_EHRPD,
                TelephonyManager.NETWORK_TYPE_HSPAP -> "3G"

                TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"
                TelephonyManager.NETWORK_TYPE_NR -> "5G"
                else -> "Tidak Diketahui"
            }
        } catch (e: SecurityException) {
            "Memerlukan Izin"
        }
    }
}
