package com.envieo.ess

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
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
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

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
                when {
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> {
                        info["connection_type"] = "WiFi"
                        // Get WiFi details
                        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        val wifiInfo = wifiManager.connectionInfo
                        if (wifiInfo != null) {
                            info["wifi_rssi"] = wifiInfo.rssi
                            info["wifi_link_speed"] = wifiInfo.linkSpeed
                            info["wifi_frequency"] = wifiInfo.frequency
                            // Signal level 0–4
                            val signalLevel = WifiManager.calculateSignalLevel(wifiInfo.rssi, 5)
                            info["wifi_signal_level"] = signalLevel
                            val signalLabel = when (signalLevel) {
                                0 -> "Sangat Lemah"
                                1 -> "Lemah"
                                2 -> "Cukup"
                                3 -> "Bagus"
                                4 -> "Sangat Bagus"
                                else -> "Tidak Diketahui"
                            }
                            info["wifi_signal_label"] = signalLabel

                            val ssid = wifiInfo.ssid
                            if (ssid != null && ssid != "<unknown ssid>") {
                                info["wifi_ssid"] = ssid.replace("\"", "")
                            }
                            info["wifi_bssid"] = wifiInfo.bssid
                        }
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> {
                        info["connection_type"] = "Mobile Data"
                        try {
                            val telephonyManager = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                            info["carrier_name"] = telephonyManager.networkOperatorName ?: "Tidak Diketahui"
                            info["network_type_name"] = getNetworkTypeName(telephonyManager)
                            info["sim_operator"] = telephonyManager.simOperatorName ?: "-"
                        } catch (e: SecurityException) {
                            info["carrier_name"] = "Memerlukan Izin"
                        }
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> {
                        info["connection_type"] = "Ethernet"
                    }
                    capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> {
                        info["connection_type"] = "VPN"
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
        } catch (e: Exception) {
            info["connection_type"] = "Error: ${e.message}"
        }

        return info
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
