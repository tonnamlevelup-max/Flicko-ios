package com.flicko.app.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.flicko.app.BuildConfig
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * เก็บข้อมูลลับ (token, ค่าเชื่อมต่อเซิร์ฟเวอร์) แบบเข้ารหัสด้วยกุญแจใน Android Keystore
 * (เทียบเท่า Keychain ฝั่ง iOS) ไม่เก็บเป็นข้อความธรรมดา
 */
class SecureStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("flicko_secure", Context.MODE_PRIVATE)

    fun put(name: String, value: String?) {
        if (value == null) {
            prefs.edit().remove(name).apply()
            return
        }
        val encrypted = runCatching { encrypt(value) }.getOrNull() ?: return
        prefs.edit().putString(name, encrypted).apply()
    }

    fun get(name: String): String? {
        val stored = prefs.getString(name, null) ?: return null
        return runCatching { decrypt(stored) }.getOrNull()
    }

    private fun key(): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (keyStore.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encrypt(plain: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val iv = cipher.iv
        val data = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(iv, Base64.NO_WRAP) + ":" + Base64.encodeToString(data, Base64.NO_WRAP)
    }

    private fun decrypt(stored: String): String {
        val parts = stored.split(":")
        require(parts.size == 2)
        val iv = Base64.decode(parts[0], Base64.NO_WRAP)
        val data = Base64.decode(parts[1], Base64.NO_WRAP)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(data), Charsets.UTF_8)
    }

    private companion object {
        const val KEYSTORE = "AndroidKeyStore"
        const val ALIAS = "flicko_secure_key"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}

data class BackendConfig(val url: String, val key: String) {
    val host: String get() = url.removePrefix("https://").substringBefore('/')
}

object BackendConfigStore {
    private const val URL_KEY = "backend.url"
    private const val KEY_KEY = "backend.key"

    /** ลำดับ: ค่าที่ CI ใส่มากับ build (GitHub Secrets) → ค่าที่เก็บไว้ ค่าที่ได้จะถูกเก็บลง SecureStore เสมอ */
    fun load(store: SecureStore): BackendConfig? {
        val bundled = make(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_PUBLISHABLE_KEY)
        if (bundled != null) {
            save(store, bundled)
            return bundled
        }
        val url = store.get(URL_KEY) ?: return null
        val key = store.get(KEY_KEY) ?: return null
        return make(url, key)
    }

    fun save(store: SecureStore, config: BackendConfig) {
        store.put(URL_KEY, config.url)
        store.put(KEY_KEY, config.key)
    }

    fun clear(store: SecureStore) {
        store.put(URL_KEY, null)
        store.put(KEY_KEY, null)
    }

    fun make(url: String, key: String): BackendConfig? {
        val cleanUrl = url.trim().trimEnd('/')
        val cleanKey = key.trim()
        if (!cleanUrl.startsWith("https://") || cleanUrl.length <= "https://".length || cleanKey.isEmpty()) return null
        return BackendConfig(cleanUrl, cleanKey)
    }
}
