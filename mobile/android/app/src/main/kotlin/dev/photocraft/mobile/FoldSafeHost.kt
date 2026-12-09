package dev.photocraft.mobile

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.unit.Constraints
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlin.math.roundToInt

/** Observe real window posture, including separating folds with zero thickness.
 * The Swift view remains one composition child when its usable region moves. */
@Composable
internal fun FoldSafeHost(activity: ComponentActivity, content: @Composable () -> Unit) {
    var barriers by remember { mutableStateOf(emptyList<WindowRegion>()) }
    var origin by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(activity) {
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).collect { info ->
            barriers = info.displayFeatures.filterIsInstance<FoldingFeature>()
                .filter { it.isSeparating || it.occlusionType == FoldingFeature.OcclusionType.FULL }
                .map { WindowRegion(it.bounds.left, it.bounds.top, it.bounds.right, it.bounds.bottom) }
        }
    }
    Layout(content = content, modifier = Modifier.fillMaxSize().onGloballyPositioned {
        origin = it.positionInWindow()
    }) { measurables, constraints ->
        val localBarriers = barriers.map {
            WindowRegion(it.left - origin.x.roundToInt(), it.top - origin.y.roundToInt(),
                it.right - origin.x.roundToInt(), it.bottom - origin.y.roundToInt())
        }
        val region = safeWindowRegion(constraints.maxWidth, constraints.maxHeight, localBarriers)
        val children = measurables.map { it.measure(Constraints.fixed(region.width, region.height)) }
        layout(constraints.maxWidth, constraints.maxHeight) {
            children.forEach { it.place(region.left, region.top) }
        }
    }
}
