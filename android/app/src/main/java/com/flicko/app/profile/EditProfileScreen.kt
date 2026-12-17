package com.flicko.app.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAppStore
import com.flicko.app.ui.Avatar
import com.flicko.app.ui.FlickoColors
import com.flicko.app.ui.SimpleTopBar

private const val BIO_LIMIT = 80
private val USERNAME_CHARS = "abcdefghijklmnopqrstuvwxyz0123456789._".toSet()

@Composable
fun EditProfileScreen(onClose: () -> Unit) {
    val store = LocalAppStore.current
    val me = store.me
    var displayName by rememberSaveable { mutableStateOf(me.displayName) }
    var username by rememberSaveable { mutableStateOf(me.username) }
    var bio by rememberSaveable { mutableStateOf(me.bio) }
    var hue by rememberSaveable { mutableStateOf(me.avatarHue) }
    var isSaving by remember { mutableStateOf(false) }
    var errorRes by remember { mutableStateOf<Int?>(null) }
    val scope = rememberCoroutineScope()

    val usernameValid = username.length in 2..24 && username.all { it in USERNAME_CHARS }
    val canSave = usernameValid && displayName.isNotBlank() && !isSaving

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlickoColors.Surface)
            .imePadding(),
    ) {
        SimpleTopBar(
            title = stringResource(R.string.profile_edit),
            onBack = onClose,
            backDescription = stringResource(R.string.common_back),
            actions = {
                TextButton(
                    enabled = canSave,
                    onClick = {
                        isSaving = true
                        errorRes = null
                        scope.launch {
                            val failure = store.updateProfile(displayName.trim(), username, bio.trim(), hue)
                            isSaving = false
                            if (failure == null) onClose() else errorRes = failure
                        }
                    },
                ) {
                    Text(
                        text = stringResource(R.string.common_save),
                        color = if (canSave) FlickoColors.Brand else FlickoColors.TextTertiary,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            },
        )
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
        ) {
            Avatar(
                user = me.copy(displayName = displayName.ifBlank { me.displayName }, avatarHue = hue),
                size = 88.dp,
                modifier = Modifier.clickable { hue = (hue + 0.13f) % 1f },
            )
            errorRes?.let { res ->
                Text(text = stringResource(res), color = FlickoColors.Brand, fontSize = 14.sp)
            }
            Text(
                text = stringResource(R.string.edit_changeColor),
                color = FlickoColors.TextSecondary,
                fontSize = 12.sp,
            )
            Spacer(modifier = Modifier.height(4.dp))
            OutlinedTextField(
                value = displayName,
                onValueChange = { displayName = it },
                label = { Text(stringResource(R.string.edit_name)) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words),
                colors = fieldColors(),
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = username,
                onValueChange = { username = it.lowercase() },
                label = { Text(stringResource(R.string.edit_username)) },
                singleLine = true,
                isError = !usernameValid,
                supportingText = { Text(stringResource(R.string.edit_usernameRule)) },
                colors = fieldColors(),
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = bio,
                onValueChange = { bio = it.take(BIO_LIMIT) },
                label = { Text(stringResource(R.string.edit_bio)) },
                minLines = 2,
                maxLines = 4,
                supportingText = { Text("${bio.length}/$BIO_LIMIT") },
                colors = fieldColors(),
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun fieldColors() = OutlinedTextFieldDefaults.colors(
    focusedBorderColor = FlickoColors.Brand,
    unfocusedBorderColor = FlickoColors.Divider,
    focusedLabelColor = FlickoColors.Brand,
    cursorColor = FlickoColors.Brand,
    focusedTextColor = Color.White,
    unfocusedTextColor = Color.White,
)
