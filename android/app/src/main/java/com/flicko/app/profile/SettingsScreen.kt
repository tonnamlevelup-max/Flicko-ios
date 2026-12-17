package com.flicko.app.profile

import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.BackgroundCheck
import com.flicko.app.feed.VideoCache
import androidx.compose.ui.platform.LocalContext
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import android.text.format.Formatter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.flicko.app.data.LocalAuth
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.os.LocaleListCompat
import com.flicko.app.BuildConfig
import com.flicko.app.R
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar

/** ภาษาในแอป ค่าเริ่มต้นเป็นอังกฤษ */
enum class AppLanguage(val tag: String, val nativeName: String) {
    English("en", "English"),
    Thai("th", "ไทย"),
}

object LanguageManager {
    fun current(): AppLanguage {
        val tag = AppCompatDelegate.getApplicationLocales().toLanguageTags()
        return if (tag.startsWith("th")) AppLanguage.Thai else AppLanguage.English
    }

    /** ตั้งเป็นอังกฤษถ้ายังไม่เคยเลือกภาษา (เรียกตอนเปิดแอป) */
    fun ensureDefault() {
        if (AppCompatDelegate.getApplicationLocales().isEmpty) {
            AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags(AppLanguage.English.tag))
        }
    }

    fun set(language: AppLanguage) {
        AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags(language.tag))
    }
}

@Composable
fun SettingsScreen(onClose: () -> Unit, onModeration: () -> Unit = {}) {
    val selected = LanguageManager.current()
    val auth = LocalAuth.current
    val store = LocalAppStore.current
    val context = LocalContext.current
    var confirmSignOut by remember { mutableStateOf(false) }

    if (confirmSignOut) {
        AlertDialog(
            onDismissRequest = { confirmSignOut = false },
            title = { Text(stringResource(R.string.settings_signOutConfirm)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmSignOut = false
                    store.reset()
                    BackgroundCheck.cancel(context)
                    BackgroundCheck.forget(context)
                    auth.signOut()
                }) {
                    Text(stringResource(R.string.settings_signOut), color = FlickoColors.Brand)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmSignOut = false }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
            containerColor = FlickoColors.SurfaceRaised,
        )
    }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface)
            .verticalScroll(rememberScrollState()),
    ) {
        SimpleTopBar(
            title = stringResource(R.string.settings_title),
            onBack = onClose,
            backDescription = stringResource(R.string.common_back),
        )
        SectionHeader(stringResource(R.string.settings_language))
        AppLanguage.entries.forEach { language ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { if (language != selected) LanguageManager.set(language) }
                    .padding(horizontal = 8.dp),
            ) {
                RadioButton(
                    selected = language == selected,
                    onClick = { if (language != selected) LanguageManager.set(language) },
                    colors = RadioButtonDefaults.colors(selectedColor = FlickoColors.Brand),
                )
                Text(text = language.nativeName, color = Color.White, fontSize = 16.sp)
            }
        }
        HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        SectionHeader(stringResource(R.string.settings_account))
        InfoRow(stringResource(R.string.settings_email), auth.email ?: "-")
        InfoRow(stringResource(R.string.settings_server), auth.serverHost)
        Text(
            text = stringResource(R.string.settings_signOut),
            color = FlickoColors.Brand,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier
                .fillMaxWidth()
                .clickable { confirmSignOut = true }
                .padding(horizontal = 20.dp, vertical = 14.dp),
        )
        HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        if (store.isAdmin) {
            SectionHeader(stringResource(R.string.mod_section))
            Text(
                text = stringResource(R.string.mod_title),
                color = Color.White,
                fontSize = 16.sp,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onModeration)
                    .padding(horizontal = 20.dp, vertical = 14.dp),
            )
            HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        }
        SectionHeader(stringResource(R.string.privacy_title))
        val privacyScope = rememberCoroutineScope()
        PrivacySwitch(stringResource(R.string.privacy_showFollowing), store.me.showFollowing) { on ->
            privacyScope.launch { store.setFollowPrivacy(on, store.me.showFollowers) }
        }
        PrivacySwitch(stringResource(R.string.privacy_showFollowers), store.me.showFollowers) { on ->
            privacyScope.launch { store.setFollowPrivacy(store.me.showFollowing, on) }
        }
        Text(
            stringResource(R.string.privacy_note),
            color = FlickoColors.TextTertiary,
            fontSize = 13.sp,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
        )
        HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        SectionHeader(stringResource(R.string.settings_notifications))
        var backgroundOn by remember { mutableStateOf(BackgroundCheck.isEnabled(context)) }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 8.dp),
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(stringResource(R.string.settings_backgroundCheck), color = Color.White, fontSize = 16.sp)
                Text(stringResource(R.string.settings_backgroundCheckNote), color = FlickoColors.TextTertiary, fontSize = 13.sp)
            }
            Switch(
                checked = backgroundOn,
                onCheckedChange = {
                    backgroundOn = it
                    BackgroundCheck.setEnabled(context, it)
                },
                colors = SwitchDefaults.colors(checkedTrackColor = FlickoColors.Brand),
            )
        }
        HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        SectionHeader(stringResource(R.string.settings_storage))
        val scope = rememberCoroutineScope()
        var cacheBytes by remember { mutableStateOf(-1L) }
        LaunchedEffect(Unit) {
            cacheBytes = withContext(Dispatchers.IO) { VideoCache.sizeBytes(context) }
        }
        InfoRow(
            stringResource(R.string.settings_videoCache),
            if (cacheBytes < 0) "…" else Formatter.formatShortFileSize(context, cacheBytes),
        )
        Text(
            text = stringResource(R.string.settings_clearCache),
            color = FlickoColors.Brand,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    scope.launch {
                        cacheBytes = withContext(Dispatchers.IO) {
                            VideoCache.clear(context)
                            VideoCache.sizeBytes(context)
                        }
                        store.toastRes = R.string.settings_cacheCleared
                    }
                }
                .padding(horizontal = 20.dp, vertical = 14.dp),
        )
        HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.padding(top = 8.dp))
        SectionHeader(stringResource(R.string.settings_about))
        InfoRow(stringResource(R.string.settings_version), "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
        InfoRow(stringResource(R.string.settings_phase), stringResource(R.string.settings_phaseValue))
    }
}

@Composable
private fun SectionHeader(text: String) {
    Text(
        text = text.uppercase(),
        color = FlickoColors.TextTertiary,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(start = 20.dp, top = 20.dp, bottom = 6.dp),
    )
}

@Composable
private fun InfoRow(title: String, value: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Text(text = title, color = Color.White, fontSize = 16.sp)
        Spacer(modifier = Modifier.weight(1f))
        Text(text = value, color = FlickoColors.TextSecondary, fontSize = 15.sp)
    }
}

@Composable
private fun PrivacySwitch(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 6.dp),
    ) {
        Text(title, color = Color.White, fontSize = 16.sp, modifier = Modifier.weight(1f))
        Switch(
            checked = checked,
            onCheckedChange = onChange,
            colors = SwitchDefaults.colors(checkedTrackColor = FlickoColors.Brand),
        )
    }
}
