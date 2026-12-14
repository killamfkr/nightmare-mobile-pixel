package com.abrah.nightmare

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Test

/** Pixel 11 (Google Tensor G6): off-NPU DiT downloads and CPU/GPU routes. */
class TensorPixelTest {

    private val g6 = DeviceProbe.Caps(
        arch = DeviceProbe.FLOOR_ARCH,
        vtcmMb = DeviceProbe.FLOOR_VTCM_MB,
        measured = false,
        soc = "TENSOR G6",
        ramBytes = 12L shl 30,
        qualcomm = false,
    )

    private val klein = ModelCatalog.byId("flux2_klein_4b")!!
    private val nf2 = ModelCatalog.byId("nitrofusion2")!!

    @After
    fun reset() {
        DitGpu.openClForTest = null
    }

    @Test
    fun tensorG6IsRecognised() {
        assertTrue(DeviceProbe.tensorChip("TENSOR G6", "Google"))
        assertTrue(DeviceProbe.tensorChip("GS201", "Google"))
        assertFalse(DeviceProbe.tensorChip("SM8750", "QTI"))
    }

    @Test
    fun kleinAndNitroFusionDownloadOnTensor() {
        assertNotNull(klein.buildFor(g6))
        assertNotNull(nf2.buildFor(g6))
        assertTrue(klein.buildFor(g6)!!.files.any { it.name == "dit.gguf" })
    }

    @Test
    fun sdxlNpuModelsStayUnavailable() {
        assertNull(ModelCatalog.sdxlModels.first().buildFor(g6))
    }

    @Test
    fun gpuRouteNeedsOpenClOnTensor() {
        DitGpu.openClForTest = false
        assertFalse(DitGpu.runs(klein, g6))
        assertTrue(SdSampler.FLUX2.ditAllOnCpu(klein, g6))
        DitGpu.openClForTest = true
        assertTrue(DitGpu.runs(klein, g6))
        assertFalse(SdSampler.FLUX2.ditAllOnCpu(klein, g6))
    }

    @Test
    fun ditGpuDefaultsOnForTensor() {
        assertTrue(Prefs.ditGpuDefault("TENSOR G6", qualcomm = false))
        assertFalse(Prefs.ditGpuDefault("SM8750", qualcomm = true))
    }
}