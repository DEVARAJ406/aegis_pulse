package com.aegispulse.zeroauth

import android.content.Context
import java.security.MessageDigest

object AegisPreferencesBridge {
    private const val PREFS_NAME = "aegispulse_bridge_prefs"
    private const val KEY_STATE = "security_state"
    private const val KEY_TRUST = "trust_score"
    private const val KEY_GUARDED = "guarded_packages"
    private const val KEY_EMERGENCY = "emergency_packages"
    private const val KEY_MASTER_HASH = "master_hash"
    private const val KEY_EMERGENCY_HASH = "emergency_hash"
    private const val KEY_TRUSTED_HASH = "trusted_hash"
    private const val KEY_FAILED_ATTEMPTS = "failed_attempts"
    private const val KEY_COOLDOWN_UNTIL = "cooldown_until_ms"

    enum class OverlayAuthResult {
        OWNER_UNLOCKED,
        EMERGENCY_ACTIVATED,
        TRUSTED_GUEST_ACTIVATED,
        INVALID_CODE,
        COOLDOWN_ACTIVE
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun updateProtectionState(
        context: Context,
        securityState: String,
        trustScore: Double,
        guardedPackages: List<String>,
        emergencyPackages: List<String>,
        masterHash: String?,
        emergencyHash: String?,
        trustedHash: String?
    ) {
        prefs(context).edit().apply {
            putString(KEY_STATE, securityState)
            putFloat(KEY_TRUST, trustScore.toFloat())
            putStringSet(KEY_GUARDED, guardedPackages.toSet())
            putStringSet(KEY_EMERGENCY, emergencyPackages.toSet())
            if (masterHash != null) putString(KEY_MASTER_HASH, masterHash)
            if (emergencyHash != null) putString(KEY_EMERGENCY_HASH, emergencyHash)
            if (trustedHash != null) putString(KEY_TRUSTED_HASH, trustedHash)
            apply()
        }
    }

    fun getSecurityState(context: Context): String =
        prefs(context).getString(KEY_STATE, "OWNER_ACTIVE") ?: "OWNER_ACTIVE"

    fun setSecurityState(context: Context, state: String) {
        prefs(context).edit().putString(KEY_STATE, state).apply()
    }

    fun getTrustScore(context: Context): Double =
        prefs(context).getFloat(KEY_TRUST, 90f).toDouble()

    fun getGuardedPackages(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_GUARDED, emptySet()) ?: emptySet()

    fun getEmergencyPackages(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_EMERGENCY, emptySet()) ?: emptySet()

    fun getCooldownRemainingSeconds(context: Context): Int {
        val until = prefs(context).getLong(KEY_COOLDOWN_UNTIL, 0L)
        val remaining = ((until - System.currentTimeMillis()) / 1000L).toInt()
        return if (remaining > 0) remaining else 0
    }

    fun verifyOverlayCode(context: Context, candidate: String): OverlayAuthResult {
        if (getCooldownRemainingSeconds(context) > 0) {
            return OverlayAuthResult.COOLDOWN_ACTIVE
        }
        val p = prefs(context)
        if (matchesSaltedSha256(candidate, p.getString(KEY_MASTER_HASH, null))) {
            resetFailures(context)
            setSecurityState(context, "OWNER_ACTIVE")
            return OverlayAuthResult.OWNER_UNLOCKED
        }
        if (matchesSaltedSha256(candidate, p.getString(KEY_EMERGENCY_HASH, null))) {
            resetFailures(context)
            setSecurityState(context, "EMERGENCY_MODE")
            return OverlayAuthResult.EMERGENCY_ACTIVATED
        }
        if (matchesSaltedSha256(candidate, p.getString(KEY_TRUSTED_HASH, null))) {
            resetFailures(context)
            setSecurityState(context, "TRUSTED_GUEST_MODE")
            return OverlayAuthResult.TRUSTED_GUEST_ACTIVATED
        }

        val fails = p.getInt(KEY_FAILED_ATTEMPTS, 0) + 1
        p.edit().putInt(KEY_FAILED_ATTEMPTS, fails).apply()
        if (fails >= 3) {
            p.edit()
                .putLong(KEY_COOLDOWN_UNTIL, System.currentTimeMillis() + 30_000L)
                .putInt(KEY_FAILED_ATTEMPTS, 0)
                .apply()
            return OverlayAuthResult.COOLDOWN_ACTIVE
        }
        return OverlayAuthResult.INVALID_CODE
    }

    private fun resetFailures(context: Context) {
        prefs(context).edit()
            .putInt(KEY_FAILED_ATTEMPTS, 0)
            .putLong(KEY_COOLDOWN_UNTIL, 0L)
            .apply()
    }

    private fun matchesSaltedSha256(candidate: String, stored: String?): Boolean {
        if (stored.isNullOrEmpty() || !stored.contains(":")) return false
        val parts = stored.split(":", limit = 2)
        if (parts.size != 2) return false
        val salt = parts[0]
        val expectedHex = parts[1]
        val digest = MessageDigest.getInstance("SHA-256")
            .digest("$salt:$candidate".toByteArray(Charsets.UTF_8))
        val actualHex = digest.joinToString("") { "%02x".format(it) }
        return actualHex == expectedHex
    }
}
