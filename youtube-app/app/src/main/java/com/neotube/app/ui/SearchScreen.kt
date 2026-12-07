package com.neotube.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.neotube.app.data.AppPrefs
import com.neotube.app.data.VideoItem

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SearchScreen(vm: HomeViewModel, bottomPad: Dp, onBack: () -> Unit, onPlay: (VideoItem) -> Unit) {
    val neo = LocalNeo.current
    var q by rememberSaveable { mutableStateOf(vm.lastQuery) }
    val recent by AppPrefs.searches.collectAsStateWithLifecycle()
    val focus = remember { FocusRequester() }
    val fm = LocalFocusManager.current
    val res = vm.search
    val list = rememberLazyListState()
    val nearEnd by remember { derivedStateOf { (list.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0) >= list.layoutInfo.totalItemsCount - 4 } }
    LaunchedEffect(nearEnd, res.canLoadMore) { if (nearEnd && res.canLoadMore) vm.moreSearch() }
    LaunchedEffect(Unit) { if (vm.lastQuery.isEmpty()) runCatching { focus.requestFocus() } }

    fun go(text: String) { q = text; fm.clearFocus(); vm.search(text) }

    LazyColumn(
        state = list,
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 12.dp, end = 12.dp, bottom = bottomPad),
    ) {
        item {
            OutlinedTextField(
                value = q, onValueChange = { q = it }, singleLine = true,
                modifier = Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 8.dp).focusRequester(focus),
                placeholder = { Text("YouTube par search karo") },
                leadingIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back") } },
                trailingIcon = {
                    if (q.isNotEmpty()) IconButton(onClick = { q = "" }) { Icon(Icons.Rounded.Close, "Clear") }
                    else Icon(Icons.Rounded.Search, null, tint = neo.accent)
                },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { go(q) }),
                colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = neo.accent, unfocusedBorderColor = neo.accent.copy(alpha = 0.5f), cursorColor = neo.accent),
                shape = RoundedCornerShape(16.dp),
            )
        }
        if (!res.loaded && !res.loading && recent.isNotEmpty()) {
            item {
                SectionTitle("Recent", trailing = { TextButton(onClick = { AppPrefs.clearSearches() }) { Text("Clear") } })
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    recent.forEach { r -> Chip(r, false) { go(r) } }
                }
            }
        }
        when {
            res.error == "NO_KEY" -> item { MessageBox("Search ke liye YouTube Data API key chahiye (Theme → Settings).") }
            res.items.isEmpty() && res.error != null -> item { MessageBox(res.error, action = "Retry", onAction = { go(q) }) }
            res.items.isEmpty() && res.loading -> item { Spacer(Modifier.height(8.dp)); LoadingCards(3) }
            res.loaded && res.items.isEmpty() -> item { MessageBox("Kuch nahi mila", icon = Icons.Rounded.Search) }
        }
        items(res.items, key = { it.id }) { v -> VideoRow(v, { onPlay(v) }) }
        if (res.items.isNotEmpty() && res.loading) item {
            Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = neo.accent, strokeWidth = 2.dp, modifier = Modifier.size(26.dp))
            }
        }
    }
}
