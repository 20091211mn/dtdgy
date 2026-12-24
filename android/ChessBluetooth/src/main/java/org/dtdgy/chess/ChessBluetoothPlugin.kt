package org.dtdgy.chess

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStream
import java.util.UUID

/**
 * Minimal Bluetooth Classic (RFCOMM) transport for the chess game.
 * Messages are single-line JSON strings terminated by '\n'.
 *
 * Godot-side API (see scripts/net.gd): is_supported, list_paired, start_host,
 * connect_to, send, stop; signals bt_connected, bt_disconnected, bt_message, bt_error.
 * Devices must already be paired in the Android system settings.
 */
@SuppressLint("MissingPermission")
class ChessBluetoothPlugin(godot: Godot) : GodotPlugin(godot) {

    private val serviceUuid: UUID = UUID.fromString("7d3b0c1e-5a2f-4c8e-9b6d-1f0a2c4e8a11")
    private val adapter: BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()
    private var server: BluetoothServerSocket? = null
    private var socket: BluetoothSocket? = null
    private var out: OutputStream? = null

    override fun getPluginName() = "ChessBluetooth"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("bt_connected", String::class.java),
        SignalInfo("bt_disconnected"),
        SignalInfo("bt_message", String::class.java),
        SignalInfo("bt_error", String::class.java),
    )

    /** Path of the bundled Stockfish binary (libstockfish.so in nativeLibraryDir) or "". */
    @UsedByGodot
    fun engine_path(): String {
        val dir = activity?.applicationInfo?.nativeLibraryDir ?: return ""
        val f = java.io.File(dir, "libstockfish.so")
        return if (f.exists()) f.absolutePath else ""
    }

    @UsedByGodot
    fun is_supported(): Boolean = adapter != null && adapter.isEnabled

    @UsedByGodot
    fun request_enable() {
        try {
            val i = android.content.Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
            activity?.startActivity(i)
        } catch (e: Exception) {
            emitSignal("bt_error", e.message ?: "enable failed")
        }
    }

    @UsedByGodot
    fun list_paired(): Array<String> = try {
        adapter?.bondedDevices?.map { "${it.name ?: it.address}|${it.address}" }?.toTypedArray() ?: emptyArray()
    } catch (e: SecurityException) {
        emitSignal("bt_error", "permission")
        emptyArray()
    }

    @UsedByGodot
    fun start_host() {
        stop()
        Thread {
            try {
                server = adapter?.listenUsingRfcommWithServiceRecord("dtdgy-chess", serviceUuid)
                val s = server?.accept() ?: return@Thread
                server?.close()
                attach(s)
            } catch (e: Exception) {
                emitSignal("bt_error", e.message ?: "host failed")
            }
        }.start()
    }

    @UsedByGodot
    fun connect_to(address: String) {
        stop()
        Thread {
            try {
                adapter?.cancelDiscovery()
                val s = adapter!!.getRemoteDevice(address).createRfcommSocketToServiceRecord(serviceUuid)
                s.connect()
                attach(s)
            } catch (e: Exception) {
                emitSignal("bt_error", e.message ?: "connect failed")
            }
        }.start()
    }

    @UsedByGodot
    fun send(json: String) {
        try {
            out?.write((json + "\n").toByteArray(Charsets.UTF_8))
            out?.flush()
        } catch (e: Exception) {
            emitSignal("bt_error", e.message ?: "send failed")
        }
    }

    @UsedByGodot
    fun stop() {
        try { socket?.close() } catch (_: Exception) {}
        try { server?.close() } catch (_: Exception) {}
        socket = null
        server = null
        out = null
    }

    private fun attach(s: BluetoothSocket) {
        socket = s
        out = s.outputStream
        emitSignal("bt_connected", s.remoteDevice.name ?: "")
        Thread {
            try {
                val reader = BufferedReader(InputStreamReader(s.inputStream, Charsets.UTF_8))
                while (true) {
                    val line = reader.readLine() ?: break
                    emitSignal("bt_message", line)
                }
            } catch (_: Exception) {
            }
            emitSignal("bt_disconnected")
        }.start()
    }
}
