package com.flicko.app.profile

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.sp
import com.flicko.app.R
import com.flicko.app.data.LocalAppStore
import com.flicko.app.data.UserProfile
import com.flicko.app.ui.FlickoColors
import kotlinx.coroutines.launch

/** ตั้งชื่อเล่นให้คนอื่น (เห็นแค่เราคนเดียว) */
@Composable
fun NicknameDialog(user: UserProfile, onDismiss: () -> Unit) {
    val store = LocalAppStore.current
    val scope = rememberCoroutineScope()
    val current = store.nickname(user.id)
    var text by remember(user.id) { mutableStateOf(current ?: "") }

    fun save(value: String) {
        onDismiss()
        scope.launch { store.setNickname(user.id, value) }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = FlickoColors.SurfaceRaised,
        title = { Text(stringResource(R.string.nickname_title), color = Color.White) },
        text = {
            Column {
                Text(
                    stringResource(R.string.nickname_body, "@" + user.username),
                    color = FlickoColors.TextSecondary,
                    fontSize = 14.sp,
                )
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it.take(30) },
                    singleLine = true,
                    placeholder = { Text(stringResource(R.string.nickname_placeholder)) },
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = Color.White,
                        unfocusedTextColor = Color.White,
                        focusedBorderColor = FlickoColors.Brand,
                        cursorColor = FlickoColors.Brand,
                    ),
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { save(text) }) {
                Text(stringResource(R.string.nickname_save), color = FlickoColors.Brand)
            }
        },
        dismissButton = {
            if (current != null) {
                TextButton(onClick = { save("") }) {
                    Text(stringResource(R.string.nickname_reset), color = FlickoColors.TextSecondary)
                }
            } else {
                TextButton(onClick = onDismiss) {
                    Text(stringResource(R.string.common_cancel), color = FlickoColors.TextSecondary)
                }
            }
        },
    )
}
