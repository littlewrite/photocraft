package dev.photocraft.mobile

/** Pixel coordinates relative to the host. A zero-width/height fold is valid. */
internal data class WindowRegion(val left: Int, val top: Int, val right: Int, val bottom: Int) {
    val width: Int get() = (right - left).coerceAtLeast(0)
    val height: Int get() = (bottom - top).coerceAtLeast(0)
    val area: Long get() = width.toLong() * height
}

/** Keep the entire editor in one unobstructed region until a two-pane shell
 * can place its canvas and inspector on opposite sides of a physical hinge.
 * Only spanning barriers split a region; out-of-window folds do nothing. */
internal fun safeWindowRegion(width: Int, height: Int, barriers: List<WindowRegion>): WindowRegion {
    var regions = listOf(WindowRegion(0, 0, width.coerceAtLeast(0), height.coerceAtLeast(0)))
    for (barrier in barriers) {
        regions = regions.flatMap { region ->
            when {
                barrier.top <= region.top && barrier.bottom >= region.bottom &&
                    barrier.left < region.right && barrier.right > region.left -> listOf(
                    region.copy(right = barrier.left.coerceIn(region.left, region.right)),
                    region.copy(left = barrier.right.coerceIn(region.left, region.right))
                )
                barrier.left <= region.left && barrier.right >= region.right &&
                    barrier.top < region.bottom && barrier.bottom > region.top -> listOf(
                    region.copy(bottom = barrier.top.coerceIn(region.top, region.bottom)),
                    region.copy(top = barrier.bottom.coerceIn(region.top, region.bottom))
                )
                else -> listOf(region)
            }
        }.filter { it.area > 0 }
    }
    return regions.maxByOrNull { it.area } ?: WindowRegion(0, 0, 0, 0)
}
