package com.example.music_app

import androidx.collection.LruCache

/**
 * Adapted from NewPipe's `InfoCache.java`
 * (`D:\newpipe\NewPipe-dev\app\src\main\java\org\schabi\newpipe\util\InfoCache.java`).
 *
 * Thread-safe in-memory LRU cache with TTL expiration and stale entry trimming
 * for NewPipe search and channel metadata (never persists history to disk).
 */
class NewPipeInfoCache {
    companion object {
        private const val MAX_ITEMS_ON_CACHE = 60
        private const val TRIM_CACHE_TO = 30
        private const val DEFAULT_EXPIRATION_MILLIS = 10 * 60 * 1000L // 10 minutes
    }

    enum class Type {
        SEARCH,
        CHANNEL,
    }

    private data class CacheEntry(
        val data: List<Map<String, Any?>>,
        val expireTimestampMillis: Long,
    ) {
        fun isExpired(): Boolean = System.currentTimeMillis() > expireTimestampMillis
    }

    private val lruCache = LruCache<String, CacheEntry>(MAX_ITEMS_ON_CACHE)

    private fun keyOf(type: Type, key: String): String = "${type.ordinal}:$key"

    fun get(type: Type, key: String): List<Map<String, Any?>>? {
        val cacheKey = keyOf(type, key)
        synchronized(lruCache) {
            val entry = lruCache.get(cacheKey) ?: return null
            if (entry.isExpired()) {
                lruCache.remove(cacheKey)
                return null
            }
            return entry.data
        }
    }

    fun put(
        type: Type,
        key: String,
        data: List<Map<String, Any?>>,
        expirationMillis: Long = DEFAULT_EXPIRATION_MILLIS,
    ) {
        val cacheKey = keyOf(type, key)
        synchronized(lruCache) {
            if (lruCache.size() >= MAX_ITEMS_ON_CACHE) {
                removeStaleLocked()
                if (lruCache.size() >= MAX_ITEMS_ON_CACHE) {
                    lruCache.trimToSize(TRIM_CACHE_TO)
                }
            }
            lruCache.put(
                cacheKey,
                CacheEntry(
                    data = data,
                    expireTimestampMillis = System.currentTimeMillis() + expirationMillis,
                ),
            )
        }
    }

    fun clear() {
        synchronized(lruCache) {
            lruCache.evictAll()
        }
    }

    private fun removeStaleLocked() {
        for ((k, v) in lruCache.snapshot()) {
            if (v.isExpired()) {
                lruCache.remove(k)
            }
        }
    }
}
