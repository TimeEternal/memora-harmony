package com.timeeternal.memora.ui.components

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.timeeternal.memora.R
import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.theme.MemoraThemeTokens

@Composable
fun MemoryPhotoImage(
    card: MemoryCard,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 0.dp,
    contentScale: ContentScale = ContentScale.Crop
) {
    val clipped = if (cornerRadius > 0.dp) modifier.clip(RoundedCornerShape(cornerRadius)) else modifier
    val uri = when {
        card.localImageUri.isNotEmpty() -> card.localImageUri
        !card.remoteImageUrl.isNullOrEmpty() -> card.remoteImageUrl
        else -> null
    }
    if (uri != null) {
        AsyncImage(
            model = uri,
            contentDescription = card.title,
            contentScale = contentScale,
            modifier = clipped.background(MemoraThemeTokens.BgSubtle)
        )
    } else if (card.visualKind == CardVisualKindConst.PHOTO_FOOD) {
        Image(
            painter = painterResource(R.drawable.sample_yakiniku),
            contentDescription = card.title,
            contentScale = contentScale,
            modifier = clipped
        )
    } else if (card.visualKind == CardVisualKindConst.PHOTO_DESK) {
        Image(
            painter = painterResource(R.drawable.sample_desk),
            contentDescription = card.title,
            contentScale = contentScale,
            modifier = clipped
        )
    } else {
        Box(modifier = clipped.background(MemoraThemeTokens.BgSubtle))
    }
}
