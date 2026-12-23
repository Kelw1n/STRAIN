package com.texasprogram.app

import com.texasprogram.app.service.CommunitySafety
import com.texasprogram.app.service.SocialService
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class CommunitySafetyTest {
    @Test fun moderatorRequiresBothServerAndIdentity() {
        val id = "66f35907cf39ad21fe170eb1"
        assertTrue(CommunitySafety.trustedRecipient(SocialService.DEFAULT_SERVER, id))
        assertFalse(CommunitySafety.trustedRecipient(SocialService.DEFAULT_SERVER, "different"))
        assertFalse(CommunitySafety.trustedRecipient("https://example.org", id))
    }

    @Test fun reportContainsOnlyReasonReferenceAndRetryId() {
        val report = CommunitySafety.reportBody("Комментарий 42", "спам" + "а".repeat(600), "retry")
        val data = Json.parseToJsonElement(report).jsonObject
        assertEquals(setOf("clientId", "text"), data.keys)
        assertEquals("retry", data.getValue("clientId").jsonPrimitive.content)
        assertEquals("Жалоба · Комментарий 42\nспам" + "а".repeat(496), data.getValue("text").jsonPrimitive.content)
    }

    @Test(expected = IllegalArgumentException::class)
    fun noBlankReason() { CommunitySafety.reportBody("42", "  ", "retry") }

    @Test fun blockingIsByIdAndReversible() {
        val base = mapOf("a" to "older")
        assertEquals(base, CommunitySafety.update(base, "me", "me", "mine", true))
        val blocked = CommunitySafety.update(base, "me", "b", "author", true)
        assertEquals("author", blocked["b"])
        assertEquals(base, CommunitySafety.update(blocked, "me", "b", "renamed", false))
    }
}
