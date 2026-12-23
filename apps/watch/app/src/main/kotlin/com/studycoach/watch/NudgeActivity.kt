package com.studycoach.watch

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import androidx.wear.activity.ConfirmationActivity
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import kotlinx.coroutines.launch

/** "Do you have 2 minutes?" with Yes and Not now. Also handles Yes from the notification. */
class NudgeActivity : ComponentActivity() {
    private var isAnswered = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == ACTION_ACCEPT) {
            accept()
            return
        }
        setContent { NudgePrompt(onYes = ::accept, onNotNow = ::decline) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == ACTION_ACCEPT) {
            accept()
        }
    }

    private fun accept() {
        if (isAnswered) {
            return
        }
        isAnswered = true
        lifecycleScope.launch {
            val isOpened = NudgeResponses.accept(this@NudgeActivity)
            showConfirmation(isOpened)
            finish()
        }
    }

    private fun decline() {
        if (isAnswered) {
            return
        }
        isAnswered = true
        NudgeResponses.decline(this)
        finish()
    }

    private fun showConfirmation(isOpened: Boolean) {
        val animation = if (isOpened) {
            ConfirmationActivity.OPEN_ON_PHONE_ANIMATION
        } else {
            ConfirmationActivity.FAILURE_ANIMATION
        }
        val message = getString(if (isOpened) R.string.opened_on_phone else R.string.phone_not_reached)
        startActivity(
            Intent(this, ConfirmationActivity::class.java)
                .putExtra(ConfirmationActivity.EXTRA_ANIMATION_TYPE, animation)
                .putExtra(ConfirmationActivity.EXTRA_MESSAGE, message),
        )
    }

    companion object {
        const val ACTION_ACCEPT = "com.studycoach.watch.action.ACCEPT_NUDGE"
    }
}

@Composable
private fun NudgePrompt(onYes: () -> Unit, onNotNow: () -> Unit) {
    MaterialTheme {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(MaterialTheme.colors.background)
                .padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = stringResource(R.string.nudge_question),
                style = MaterialTheme.typography.title3,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(10.dp))
            Chip(
                onClick = onYes,
                label = { Text(stringResource(R.string.nudge_yes)) },
                modifier = Modifier.fillMaxWidth(),
                colors = ChipDefaults.primaryChipColors(),
            )
            Spacer(Modifier.height(6.dp))
            Chip(
                onClick = onNotNow,
                label = { Text(stringResource(R.string.nudge_not_now)) },
                modifier = Modifier.fillMaxWidth(),
                colors = ChipDefaults.secondaryChipColors(),
            )
        }
    }
}
