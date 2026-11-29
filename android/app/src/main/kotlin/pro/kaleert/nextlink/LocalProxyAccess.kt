package pro.kaleert.nextlink

import org.json.JSONArray
import org.json.JSONObject
import java.net.Authenticator
import java.net.PasswordAuthentication
import java.util.UUID

/** Android loopback sockets are shared by apps. Keep the TUN bridge and its
 * HTTP diagnostics authenticated with a credential held inside this process. */
internal object LocalProxyAccess {
    const val username = "nextlink"
    val password = UUID.randomUUID().toString()
    val credentials get() = "$username:$password"

    fun protect(config: String, core: String, splitTunnel: Boolean): String {
        val root = JSONObject(config)
        val source = root.optJSONArray("inbounds") ?: JSONArray()
        val inbounds = JSONArray()
        val singBox = core == "SINGBOX"
        for (index in 0 until source.length()) {
            val inbound = source.getJSONObject(index)
            val tag = inbound.optString("tag")
            val protocol = inbound.optString(if (singBox) "type" else "protocol")
            val internal = inbound.optString("listen") == "127.0.0.1" &&
                ((protocol == "http" && tag in setOf("http", "app-http")) ||
                    (protocol == "socks" && tag in setOf("socks", "app-socks")))
            if (internal) {
                if (singBox) {
                    inbound.put("users", JSONArray().put(
                        JSONObject().put("username", username).put("password", password)
                    ))
                } else {
                    val settings = inbound.optJSONObject("settings") ?: JSONObject()
                    settings.put("accounts", JSONArray().put(
                        JSONObject().put("user", username).put("pass", password)
                    ))
                    if (protocol == "socks") settings.put("auth", "password")
                    inbound.put("settings", settings)
                }
            } else if (splitTunnel) {
                val authorizedLan = tag == "lan-http" && protocol == "http" &&
                    (if (singBox) inbound.optJSONArray("users")
                    else inbound.optJSONObject("settings")?.optJSONArray("accounts"))
                        ?.length()?.let { it > 0 } == true
                if (!authorizedLan) continue
            }
            inbounds.put(inbound)
        }
        root.put("inbounds", inbounds)
        if (splitTunnel) {
            root.remove("api")
            root.remove("metrics")
            root.optJSONObject("experimental")?.remove("clash_api")
            root.optJSONObject("experimental")?.remove("v2ray_api")
        }
        return root.toString()
    }

    fun installHttpAuthenticator(port: Int) {
        Authenticator.setDefault(object : Authenticator() {
            override fun getPasswordAuthentication(): PasswordAuthentication? =
                if (requestorType == RequestorType.PROXY &&
                    requestingHost == "127.0.0.1" && requestingPort == port &&
                    requestingScheme.equals("basic", ignoreCase = true)
                ) PasswordAuthentication(username, password.toCharArray()) else null
        })
    }
}
