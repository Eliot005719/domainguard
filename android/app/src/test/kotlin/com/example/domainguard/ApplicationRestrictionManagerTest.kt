package com.example.domainguard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ApplicationRestrictionManagerTest {
    @Test
    fun selectedPackagesAndRestrictionsSurviveManagerRecreation() {
        var now = 1_000_000L
        val storage = MemoryRestrictionStorage()
        val scheduler = RecordingExpiryScheduler()
        val firstManager = manager(storage, scheduler, { now })
        firstManager.setSelectedPackages(setOf("org.example.video"))

        val created = firstManager.createSelectedRestrictions(
            listOf(ApplicationSelection("org.example.video", "Video")),
            60_000L,
        ).single()

        val restartedManager = manager(storage, scheduler, { now })
        assertEquals(setOf("org.example.video"), restartedManager.selectedPackages())
        assertEquals(created, restartedManager.restoreAfterRestartOrBoot().single())
        assertEquals(1_060_000L, scheduler.nextExpiry)
    }

    @Test
    fun restrictionsExpireAtDeadlineAndRebootRestoresNextAlarm() {
        var now = 2_000_000L
        val storage = MemoryRestrictionStorage()
        val scheduler = RecordingExpiryScheduler()
        val manager = manager(storage, scheduler, { now })
        manager.setSelectedPackages(setOf("org.example.video"))
        val created = manager.createSelectedRestrictions(
            listOf(ApplicationSelection("org.example.video", "Video")),
            10_000L,
        ).single()

        assertEquals(10_000L, created.remainingMillis(now))
        assertEquals(created, manager.activeRestrictionFor("org.example.video"))
        now = created.expiresAtEpochMillis

        val bootRestored = manager(storage, scheduler, { now })
            .restoreAfterRestartOrBoot()
            .single()
        assertEquals(ApplicationRestrictionStatus.EXPIRED, bootRestored.status)
        assertEquals(0L, bootRestored.remainingMillis(now))
        assertNull(manager(storage, scheduler, { now })
            .activeRestrictionFor("org.example.video"))
        assertNull(scheduler.nextExpiry)
    }

    @Test
    fun packageMatchingIsExactAndExcludesDomainGuard() {
        val now = 3_000_000L
        val storage = MemoryRestrictionStorage()
        val manager = manager(storage, RecordingExpiryScheduler(), { now })
        manager.setSelectedPackages(setOf("org.example.video"))
        manager.createSelectedRestrictions(
            listOf(ApplicationSelection("org.example.video", "Video")),
            30_000L,
        )

        assertEquals(
            "org.example.video",
            manager.activeRestrictionFor("org.example.video")?.packageName,
        )
        assertNull(manager.activeRestrictionFor("org.example.video.extra"))
        assertNull(manager.activeRestrictionFor("com.example.domainguard"))
        assertFalse(
            manager.restrictions().any {
                it.packageName == "com.example.domainguard"
            },
        )
    }

    @Test
    fun legacyApplicationSelectionMigratesOnlyOnce() {
        val storage = MemoryRestrictionStorage()
        val manager = manager(storage, RecordingExpiryScheduler()) { 5_000_000L }

        assertTrue(manager.migrateLegacySelectionOnce(setOf("org.example.video")))
        manager.setSelectedPackages(emptySet())

        assertFalse(manager.migrateLegacySelectionOnce(setOf("org.example.video")))
        assertTrue(manager.selectedPackages().isEmpty())
    }

    @Test
    fun emergencyRecoveryIsRecordedAndStopsMatching() {
        val now = 4_000_000L
        val storage = MemoryRestrictionStorage()
        val manager = manager(storage, RecordingExpiryScheduler(), { now })
        manager.setSelectedPackages(setOf("org.example.video"))
        val restriction = manager.createSelectedRestrictions(
            listOf(ApplicationSelection("org.example.video", "Video")),
            60_000L,
        ).single()

        val recovered = manager.emergencyRecover(restriction.id)

        assertEquals(ApplicationRestrictionStatus.RECOVERED, recovered?.status)
        assertEquals(now, recovered?.recoveredAtEpochMillis)
        assertNull(manager.activeRestrictionFor("org.example.video"))
        assertEquals(recovered, storage.loadRestrictions().single())
    }

    @Test
    fun expiredRecordIsInactiveEvenBeforeStatusRefresh() {
        val record = RestrictedApplication(
            id = "restriction-id",
            packageName = "org.example.video",
            appName = "Video",
            startedAtEpochMillis = 100L,
            expiresAtEpochMillis = 200L,
            status = ApplicationRestrictionStatus.ACTIVE,
        )

        assertTrue(record.isActiveAt(199L))
        assertEquals(1L, record.remainingMillis(199L))
        assertFalse(record.isActiveAt(200L))
        assertEquals(ApplicationRestrictionStatus.EXPIRED, record.expireIfDue(200L).status)
    }

    private fun manager(
        storage: MemoryRestrictionStorage,
        scheduler: RecordingExpiryScheduler,
        now: () -> Long,
    ) = ApplicationRestrictionManager(
        storage = storage,
        expiryScheduler = scheduler,
        now = now,
        ownPackageName = "com.example.domainguard",
    )

    private class MemoryRestrictionStorage : ApplicationRestrictionStorage {
        private var restrictions = emptyList<RestrictedApplication>()
        private var selected = emptySet<String>()
        private var legacySelectionMigrated = false

        override fun loadRestrictions() = restrictions.toList()
        override fun saveRestrictions(restrictions: List<RestrictedApplication>) {
            this.restrictions = restrictions.toList()
        }

        override fun loadSelectedPackages() = selected.toSet()
        override fun saveSelectedPackages(packageNames: Set<String>) {
            selected = packageNames.toSet()
        }

        override fun migrateLegacySelectionOnce(packageNames: Set<String>): Boolean {
            if (legacySelectionMigrated) return false
            selected = selected + packageNames
            legacySelectionMigrated = true
            return true
        }
    }

    private class RecordingExpiryScheduler : RestrictionExpiryScheduler {
        var nextExpiry: Long? = null
        override fun scheduleNextExpiry(epochMillis: Long?) {
            nextExpiry = epochMillis
        }
    }
}
