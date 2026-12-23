package com.texasprogram.app.service

import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

internal object CommunitySafety {
    const val moderator = "kelw1n"
    private const val moderatorId = "66f35907cf39ad21fe170eb1"

    fun trustedRecipient(server: String, id: String) =
        server == SocialService.DEFAULT_SERVER && id == moderatorId

    fun reportBody(target: String, reason: String, clientId: String): String {
        require(reason.isNotBlank())
        return buildJsonObject {
            put("text", "Жалоба · $target\n${reason.trim().take(500)}")
            put("clientId", clientId)
        }.toString()
    }

    fun update(blocked: Map<String, String>, ownId: String?, id: String, name: String, block: Boolean) = when {
        !block -> blocked - id
        id == ownId || id.isBlank() -> blocked
        else -> blocked + (id to name)
    }
}
