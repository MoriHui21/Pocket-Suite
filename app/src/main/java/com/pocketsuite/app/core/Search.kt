package com.pocketsuite.app.core

import com.pocketsuite.app.notes.noteHits
import com.pocketsuite.app.planner.habitHits
import com.pocketsuite.app.planner.plannerHits

/** One search result: which mini-app it belongs to, and the text to show. */
class SearchHit(val appTitle: String, val text: String)

/**
 * Shared search. Every mini-app can add a provider to this list:
 * a function that takes what the user typed and returns matching hits.
 */
object SearchRegistry {
    val providers = mutableListOf<(String) -> List<SearchHit>>(::testItemHits, ::plannerHits, ::habitHits, ::noteHits)

    fun search(query: String): List<SearchHit> = providers.flatMap { it(query) }
}

private fun testItemHits(query: String): List<SearchHit> {
    val item = SuiteStore.get("test.item")
    return if (item != null && item.contains(query, ignoreCase = true)) {
        listOf(SearchHit("Settings", "Test item: $item"))
    } else {
        emptyList()
    }
}