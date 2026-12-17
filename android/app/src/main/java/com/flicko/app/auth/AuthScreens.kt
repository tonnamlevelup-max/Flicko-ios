package com.flicko.app.auth

import android.content.ActivityNotFoundException
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MarkEmailUnread
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAuth
import com.flicko.app.ui.FlickoColors
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private val USERNAME_CHARS = "abcdefghijklmnopqrstuvwxyz0123456789._".toSet()

fun isValidUsername(username: String): Boolean =
    username.length in 2..24 && username.all { it in USERNAME_CHARS }

@Composable
fun FlickoLogo(size: Dp = 76.dp) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(size)
                .clip(RoundedCornerShape(size * 0.27f))
                .background(FlickoColors.BrandGradient),
        ) {
            Icon(Icons.Filled.PlayArrow, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.6f))
        }
        Spacer(modifier = Modifier.height(12.dp))
        Text("Flicko", color = Color.White, fontSize = (size.value * 0.4f).sp, fontWeight = FontWeight.ExtraBold)
    }
}

@Composable
fun SplashScreen() {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background),
    ) {
        FlickoLogo()
        Spacer(modifier = Modifier.height(24.dp))
        CircularProgressIndicator(color = FlickoColors.Brand)
    }
}

@Composable
private fun AuthScaffold(content: @Composable () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background)
            .statusBarsPadding()
            .imePadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 24.dp, vertical = 24.dp),
    ) {
        content()
    }
}

@Composable
private fun AuthField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    isPassword: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        visualTransformation = if (isPassword) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = if (isPassword) KeyboardType.Password else keyboardType),
        colors = OutlinedTextFieldDefaults.colors(
            focusedBorderColor = FlickoColors.Brand,
            unfocusedBorderColor = FlickoColors.Divider,
            focusedLabelColor = FlickoColors.Brand,
            cursorColor = FlickoColors.Brand,
            focusedTextColor = Color.White,
            unfocusedTextColor = Color.White,
        ),
        modifier = Modifier.fillMaxWidth(),
    )
}

@Composable
private fun PrimaryButton(title: String, isBusy: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val active = enabled && !isBusy
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .height(50.dp)
            .clip(RoundedCornerShape(12.dp))
            .then(
                if (enabled) Modifier.background(FlickoColors.BrandGradient) else Modifier.background(FlickoColors.SurfaceRaised),
            )
            .clickable(enabled = active, onClick = onClick),
    ) {
        if (isBusy) {
            CircularProgressIndicator(color = Color.White, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
        } else {
            Text(title, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun AuthError() {
    val auth = LocalAuth.current
    val res = auth.errorRes
    val raw = auth.errorRaw
    if (res == null && raw.isNullOrEmpty()) return
    Column(modifier = Modifier.fillMaxWidth()) {
        res?.let { Text(stringResource(it), color = FlickoColors.Brand, fontSize = 14.sp, fontWeight = FontWeight.SemiBold) }
        if (!raw.isNullOrEmpty()) {
            Text(raw, color = FlickoColors.TextSecondary, fontSize = 12.sp)
        }
    }
}

/** เลือกวันเกิด (ค่าเริ่มต้น 18 ปีที่แล้ว) */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun BirthDateField(date: LocalDate, onChange: (LocalDate) -> Unit) {
    var open by rememberSaveable { mutableStateOf(false) }
    val formatted = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(4.dp))
                .border(1.dp, FlickoColors.Divider, RoundedCornerShape(4.dp))
                .clickable { open = true }
                .padding(horizontal = 16.dp, vertical = 16.dp),
        ) {
            Text(stringResource(R.string.auth_birthDate), color = FlickoColors.TextSecondary, fontSize = 15.sp, modifier = Modifier.weight(1f))
            Text(formatted, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(
            stringResource(R.string.auth_birthDateHint),
            color = FlickoColors.TextTertiary,
            fontSize = 12.sp,
            modifier = Modifier.padding(top = 4.dp),
        )
    }
    if (open) {
        val state = rememberDatePickerState(
            initialSelectedDateMillis = date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        )
        DatePickerDialog(
            onDismissRequest = { open = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { millis ->
                        onChange(Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate())
                    }
                    open = false
                }) { Text(stringResource(R.string.common_done)) }
            },
            dismissButton = {
                TextButton(onClick = { open = false }) { Text(stringResource(R.string.common_cancel)) }
            },
        ) {
            DatePicker(state = state)
        }
    }
}

private fun defaultBirthDate(): LocalDate = LocalDate.now().minusYears(18)

// ---------- Sign in / Sign up ----------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SignInScreen() {
    val auth = LocalAuth.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var isSignUp by rememberSaveable { mutableStateOf(false) }
    var email by rememberSaveable { mutableStateOf("") }
    var password by rememberSaveable { mutableStateOf("") }
    var username by rememberSaveable { mutableStateOf("") }
    var displayName by rememberSaveable { mutableStateOf("") }
    var birthEpochDay by rememberSaveable { mutableStateOf(defaultBirthDate().toEpochDay()) }

    val hasEmail = email.contains("@") && email.contains(".")
    val canSubmit = hasEmail && password.length >= 6 && (!isSignUp || isValidUsername(username))

    AuthScaffold {
        Spacer(modifier = Modifier.height(24.dp))
        FlickoLogo()
        Text(
            stringResource(if (isSignUp) R.string.auth_signUpTitle else R.string.auth_signInTitle),
            color = FlickoColors.TextSecondary,
            fontSize = 15.sp,
            textAlign = TextAlign.Center,
        )
        SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
            SegmentedButton(
                selected = !isSignUp,
                onClick = {
                    isSignUp = false
                    auth.clearError()
                },
                shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
            ) { Text(stringResource(R.string.auth_signIn)) }
            SegmentedButton(
                selected = isSignUp,
                onClick = {
                    isSignUp = true
                    auth.clearError()
                },
                shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
            ) { Text(stringResource(R.string.auth_signUp)) }
        }
        AuthField(email, { email = it.trim() }, stringResource(R.string.auth_email), keyboardType = KeyboardType.Email)
        AuthField(password, { password = it }, stringResource(R.string.auth_password), isPassword = true)
        if (isSignUp) {
            AuthField(username, { username = it.lowercase().trim() }, stringResource(R.string.edit_username))
            if (username.isNotEmpty() && !isValidUsername(username)) {
                Text(
                    stringResource(R.string.edit_usernameRule),
                    color = FlickoColors.Brand,
                    fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            AuthField(displayName, { displayName = it }, stringResource(R.string.edit_name))
            BirthDateField(LocalDate.ofEpochDay(birthEpochDay)) { birthEpochDay = it.toEpochDay() }
        }
        AuthError()
        PrimaryButton(
            title = stringResource(if (isSignUp) R.string.auth_createAccount else R.string.auth_signIn),
            isBusy = auth.isBusy,
            enabled = canSubmit,
        ) {
            if (isSignUp) {
                auth.signUp(email, password, username, displayName.trim(), LocalDate.ofEpochDay(birthEpochDay))
            } else {
                auth.signIn(email, password)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.weight(1f))
            Text(
                stringResource(R.string.auth_or),
                color = FlickoColors.TextTertiary,
                fontSize = 13.sp,
                modifier = Modifier.padding(horizontal = 10.dp),
            )
            HorizontalDivider(color = FlickoColors.Divider, modifier = Modifier.weight(1f))
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
            modifier = Modifier
                .fillMaxWidth()
                .height(50.dp)
                .clip(RoundedCornerShape(12.dp))
                .border(1.dp, FlickoColors.Divider, RoundedCornerShape(12.dp))
                .clickable(enabled = !auth.isBusy) {
                    scope.launch {
                        auth.googleSignInIntent()?.let { intent ->
                            try {
                                context.startActivity(intent)
                            } catch (e: ActivityNotFoundException) {
                                auth.errorRes = R.string.error_generic
                            }
                        }
                    }
                },
        ) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(26.dp)
                    .clip(CircleShape)
                    .background(Color.White),
            ) {
                Text("G", color = Color.Black, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp)
            }
            Spacer(modifier = Modifier.size(10.dp))
            Text(stringResource(R.string.auth_google), color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        }
        Text(
            stringResource(R.string.auth_terms),
            color = FlickoColors.TextTertiary,
            fontSize = 12.sp,
            textAlign = TextAlign.Center,
        )
    }
}

// ---------- Check email ----------

@Composable
fun CheckEmailScreen(email: String) {
    val auth = LocalAuth.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Background)
            .padding(32.dp),
    ) {
        Icon(Icons.Filled.MarkEmailUnread, contentDescription = null, tint = FlickoColors.Brand, modifier = Modifier.size(56.dp))
        Spacer(modifier = Modifier.height(16.dp))
        Text(stringResource(R.string.auth_checkEmailTitle), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            stringResource(R.string.auth_checkEmailBody, email),
            color = FlickoColors.TextSecondary,
            fontSize = 15.sp,
            textAlign = TextAlign.Center,
        )
        Spacer(modifier = Modifier.height(20.dp))
        PrimaryButton(stringResource(R.string.auth_backToSignIn), isBusy = false, enabled = true) { auth.backToSignIn() }
    }
}

// ---------- Onboarding (Google ครั้งแรก) ----------

@Composable
fun OnboardingScreen() {
    val auth = LocalAuth.current
    var username by rememberSaveable { mutableStateOf("") }
    var displayName by rememberSaveable { mutableStateOf("") }
    var birthEpochDay by rememberSaveable { mutableStateOf(defaultBirthDate().toEpochDay()) }
    var prefilled by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (!prefilled) {
            prefilled = true
            auth.me?.let { me ->
                if (isValidUsername(me.username) && !me.username.startsWith("user")) username = me.username
                displayName = me.displayName
            }
        }
    }

    AuthScaffold {
        Spacer(modifier = Modifier.height(24.dp))
        FlickoLogo(60.dp)
        Text(stringResource(R.string.onboarding_title), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Text(
            stringResource(R.string.onboarding_body),
            color = FlickoColors.TextSecondary,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
        )
        AuthField(username, { username = it.lowercase().trim() }, stringResource(R.string.edit_username))
        Text(
            stringResource(R.string.edit_usernameRule),
            color = if (username.isEmpty() || isValidUsername(username)) FlickoColors.TextTertiary else FlickoColors.Brand,
            fontSize = 12.sp,
            modifier = Modifier.fillMaxWidth(),
        )
        AuthField(displayName, { displayName = it }, stringResource(R.string.edit_name))
        BirthDateField(LocalDate.ofEpochDay(birthEpochDay)) { birthEpochDay = it.toEpochDay() }
        AuthError()
        PrimaryButton(stringResource(R.string.onboarding_continue), isBusy = auth.isBusy, enabled = isValidUsername(username)) {
            auth.completeOnboarding(username, displayName.trim(), LocalDate.ofEpochDay(birthEpochDay))
        }
        TextButton(onClick = { auth.signOut() }) {
            Text(stringResource(R.string.settings_signOut), color = FlickoColors.TextSecondary)
        }
    }
}

// ---------- Server setup (ใช้เมื่อ build ไม่มีค่า Supabase มาให้) ----------

@Composable
fun ServerSetupScreen() {
    val auth = LocalAuth.current
    var url by rememberSaveable { mutableStateOf("https://") }
    var key by rememberSaveable { mutableStateOf("") }
    AuthScaffold {
        Spacer(modifier = Modifier.height(24.dp))
        FlickoLogo(60.dp)
        Text(stringResource(R.string.server_title), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        Text(
            stringResource(R.string.server_body),
            color = FlickoColors.TextSecondary,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
        )
        AuthField(url, { url = it.trim() }, "https://xxxx.supabase.co", keyboardType = KeyboardType.Uri)
        AuthField(key, { key = it.trim() }, "sb_publishable_…")
        AuthError()
        PrimaryButton(stringResource(R.string.common_save), isBusy = false, enabled = key.isNotEmpty()) {
            auth.saveServer(url, key)
        }
    }
}
