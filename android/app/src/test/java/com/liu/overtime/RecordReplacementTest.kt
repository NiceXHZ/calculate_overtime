package com.liu.overtime

import android.content.Context
import com.liu.overtime.data.RecordStore
import com.liu.overtime.domain.RecordCodec
import java.io.File
import java.time.Instant
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class RecordReplacementTest {
    private lateinit var store: RecordStore
    private lateinit var dir: File
    private val primary get() = File(dir, "overtime_log.json")
    private val history get() = File(dir, "history")
    private val instant = Instant.parse("2026-10-15T01:00:00Z")
    private val backup = """{"2026-10-16":{"entries":["2026-10-16T09:00:00+08:00"],"note":"外勤"}}"""

    @Before fun setup() {
        val context = RuntimeEnvironment.getApplication() as Context
        dir = File(context.filesDir, "attendance")
        dir.deleteRecursively()
        store = RecordStore::class.java.getDeclaredConstructor(Context::class.java)
            .apply { isAccessible = true }.newInstance(context)
    }

    @Test fun replacesInsteadOfMergingAndCanRestorePreviousRecords() {
        store.punch(instant)
        val original = primary.readText()
        store.replace(backup)
        assertEquals(RecordCodec.decode(backup), store.state.value.records)
        assertEquals(store.export(), primary.readText())
        val snapshots = history.list()!!.sorted()
        store.replace(backup)
        assertEquals(snapshots, history.list()!!.sorted())
        store.recoverLatest()
        assertEquals(original, primary.readText())
    }

    @Test fun rejectsEmptyMalformedAndOversizedFilesBeforeModifyingHistory() {
        store.punch(instant)
        val original = primary.readText()
        val snapshots = history.list()!!.sorted()
        for (text in listOf("{}", """{"2026-10-16":{"entries":[]}}""", "broken",
            backup.replace("09:00", "25:00"), backup + " ".repeat(RecordCodec.MAX_BYTES))) {
            assertTrue(runCatching { store.replace(text) }.isFailure)
            assertEquals(original, store.export())
            assertEquals(original, primary.readText())
            assertEquals(snapshots, history.list()!!.sorted())
        }
    }

    @Test fun preservesUnreadableOriginalOutsideHistory() {
        val damaged = byteArrayOf(0, -1, 13, 10)
        primary.writeBytes(damaged)
        store.load()
        assertNotNull(store.state.value.error)
        store.replace(backup)
        assertNull(store.state.value.error)
        assertEquals(RecordCodec.decode(backup), RecordCodec.decode(primary.readText()))
        assertTrue(history.list()!!.isEmpty())
        assertArrayEquals(damaged, dir.listFiles()!!.single { it.name.startsWith("damaged-") }.readBytes())
    }

    @Test fun backupFailureAndAtomicWriteFailureLeaveOriginalIntact() {
        store.punch(instant)
        val original = primary.readText()
        assertTrue(history.deleteRecursively())
        history.writeText("blocked")
        assertTrue(runCatching { store.replace(backup) }.isFailure)
        assertEquals(original, primary.readText())
        assertEquals(original, store.export())
        assertTrue(history.delete())
        assertTrue(history.mkdir())
        assertTrue(File(primary.path + ".new").mkdir())
        assertTrue(runCatching { store.replace(backup) }.isFailure)
        assertTrue(history.list()!!.isEmpty())
        assertEquals(original, primary.readText())
        assertEquals(original, store.export())
    }
}
