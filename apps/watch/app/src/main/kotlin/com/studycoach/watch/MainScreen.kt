package com.studycoach.watch

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import com.studycoach.watch.nudge.NudgeConfig

/** What the main screen shows. */
data class MainScreenState(
    val isEnabled: Boolean = false,
    val hasHeartRateSensor: Boolean = true,
    val restingBpm: Int = NudgeConfig().defaultRestingBpm,
    val isRestingLearned: Boolean = false,
    @StringRes val messageRes: Int? = null,
)

@Composable
fun MainScreen(
    state: MainScreenState,
    onTurnOn: () -> Unit,
    onTurnOff: () -> Unit,
    onTryNudge: () -> Unit,
) {
    MaterialTheme {
        ScalingLazyColumn(modifier = Modifier.fillMaxWidth()) {
            item { CenteredText(stringResource(R.string.main_title), isTitle = true) }
            item { CenteredText(stringResource(if (state.isEnabled) R.string.main_on else R.string.main_off)) }
            item { CenteredText(restingText(state)) }
            if (!state.hasHeartRateSensor) {
                item { CenteredText(stringResource(R.string.no_heart_rate)) }
            }
            state.messageRes?.let { message -> item { CenteredText(stringResource(message)) } }
            item {
                Chip(
                    onClick = if (state.isEnabled) onTurnOff else onTurnOn,
                    label = { Text(stringResource(if (state.isEnabled) R.string.turn_off else R.string.turn_on)) },
                    modifier = Modifier.fillMaxWidth(),
                    enabled = state.hasHeartRateSensor || state.isEnabled,
                )
            }
            item {
                Chip(
                    onClick = onTryNudge,
                    label = { Text(stringResource(R.string.try_nudge)) },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ChipDefaults.secondaryChipColors(),
                )
            }
        }
    }
}

@Composable
private fun restingText(state: MainScreenState): String =
    if (state.isRestingLearned) {
        stringResource(R.string.resting_learned, state.restingBpm)
    } else {
        stringResource(R.string.resting_learning, state.restingBpm)
    }

@Composable
private fun CenteredText(text: String, isTitle: Boolean = false) {
    Text(
        text = text,
        modifier = Modifier.fillMaxWidth(),
        textAlign = TextAlign.Center,
        style = if (isTitle) MaterialTheme.typography.title3 else MaterialTheme.typography.body2,
    )
}
