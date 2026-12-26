package com.ryan.anymex

import android.Manifest
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.provider.Settings
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import java.io.BufferedReader
import java.io.InputStreamReader
import java.nio.charset.StandardCharsets
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlin.math.min

object LogcatCollector {
    private const val MAX_OUTPUT_BYTES = 6 * 1024 * 1024
    private const val TIMEOUT_SECONDS = 15L
    private val VALID_LEVELS = setOf("V", "D", "I", "W", "E", "F", "A")
    private val LOG_LINE_PATTERN = Regex("^\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}\\.\\d{3} ")

    private fun hasLogLines(text: String): Boolean =
        text.lineSequence().any { LOG_LINE_PATTERN.containsMatchIn(it) }

    fun getStatus(context: Context): Map<String, Any> {
        val hasReadLogs = context.checkCallingOrSelfPermission(Manifest.permission.READ_LOGS) ==
            PackageManager.PERMISSION_GRANTED
        return mapOf(
            "hasReadLogs" to hasReadLogs,
            "pid" to Process.myPid(),
            "uid" to Process.myUid(),
            "sdk" to Build.VERSION.SDK_INT,
            "isDebuggable" to (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0)
        )
    }

    fun readLogcat(context: Context, args: Map<String, Any?>): Map<String, Any> {
        val status = getStatus(context)
        val hasReadLogs = status["hasReadLogs"] == true
        val ownPid = status["pid"] as Int
        val ownUid = status["uid"] as Int
        val sdk = status["sdk"] as Int
        val requestedLines = (args["lines"] as? Number)?.toInt() ?: 1500
        val lines = min(max(requestedLines, 50), 20000)
        val ownProcessOnly = args["ownProcessOnly"] == true
        val requestedPid = (args["pid"] as? Number)?.toInt()?.takeIf { it > 0 }
        val rawLevel = (args["minLevel"] as? String)?.trim()?.uppercase()
        val minLevel = rawLevel?.takeIf { it in VALID_LEVELS }
        val rawTag = (args["tag"] as? String)?.trim()
        val tag = rawTag?.takeIf { it.isNotEmpty() && it.matches(Regex("[A-Za-z0-9_.:*?-]+")) }

        val systemScope = hasReadLogs && !ownProcessOnly && requestedPid == null
        val targetPid = requestedPid ?: ownPid

        fun buildCommand(pid: Int?, uid: Int? = null): List<String> {
            val cmd = mutableListOf("logcat", "-d", "-v", "threadtime", "-t", lines.toString())
            if (pid != null) {
                cmd.add("--pid=$pid")
            } else if (uid != null) {
                cmd.add("--uid=$uid")
            }
            val levelSpec = minLevel ?: "V"
            if (tag != null) {
                cmd.addAll(listOf("-s", "$tag:$levelSpec"))
            } else if (minLevel != null) {
                cmd.addAll(listOf("-s", "*:$levelSpec"))
            }
            return cmd
        }

        fun capture(command: List<String>): Pair<String, Boolean> {
            val process = ProcessBuilder(command)
                .redirectErrorStream(true)
                .start()

            val output = StringBuilder()
            var totalBytes = 0
            var truncated = false
            val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(TIMEOUT_SECONDS)

            BufferedReader(InputStreamReader(process.inputStream, StandardCharsets.UTF_8)).use { reader ->
                var line: String?
                while (reader.readLine().also { line = it } != null) {
                    if (System.nanoTime() > deadline) {
                        truncated = true
                        break
                    }
                    val bytes = line!!.toByteArray(StandardCharsets.UTF_8).size + 1
                    if (totalBytes + bytes > MAX_OUTPUT_BYTES) {
                        truncated = true
                        break
                    }
                    output.append(line).append('\n')
                    totalBytes += bytes
                }
            }

            if (!process.waitFor(2, TimeUnit.SECONDS)) {
                process.destroyForcibly()
                truncated = true
            }
            return output.toString() to truncated
        }

        var usedCommand = when {
            requestedPid != null -> buildCommand(requestedPid)
            ownProcessOnly -> buildCommand(ownPid)
            hasReadLogs -> buildCommand(null)
            sdk >= Build.VERSION_CODES.R -> buildCommand(null, ownUid)
            else -> buildCommand(ownPid)
        }

        return try {
            val primary = capture(usedCommand)
            var text = primary.first
            var truncated = primary.second

            if (!hasLogLines(text) && !hasReadLogs && requestedPid == null &&
                usedCommand.none { it.startsWith("--pid=") }) {
                usedCommand = buildCommand(ownPid)
                val fallback = capture(usedCommand)
                text = fallback.first
                truncated = fallback.second
            }

            mapOf(
                "success" to true,
                "output" to text,
                "hasReadLogs" to hasReadLogs,
                "scope" to if (systemScope) "system" else "own_process",
                "pid" to targetPid,
                "truncated" to truncated,
                "command" to usedCommand.joinToString(" ")
            )
        } catch (e: Exception) {
            mapOf(
                "success" to false,
                "output" to "",
                "hasReadLogs" to hasReadLogs,
                "scope" to if (systemScope) "system" else "own_process",
                "pid" to targetPid,
                "truncated" to false,
                "error" to (e.message ?: e.javaClass.simpleName),
                "command" to usedCommand.joinToString(" ")
            )
        }
    }

    fun getProcessExits(context: Context): List<Map<String, Any>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        return try {
            val manager = context.getSystemService(ActivityManager::class.java)
            manager.getHistoricalProcessExitReasons(context.packageName, 0, 20).map { info ->
                mapOf<String, Any>(
                    "timestamp" to info.timestamp,
                    "reason" to info.reason,
                    "description" to (info.description ?: ""),
                    "status" to info.status,
                    "processName" to (info.processName ?: ""),
                    "pid" to info.pid,
                    "pss" to info.pss,
                    "rss" to info.rss
                )
            }
        } catch (e: Exception) {
            emptyList()
        }
    }

    fun openDeveloperOptions(context: Context): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    fun clearLogcat(context: Context, args: Map<String, Any?>): Map<String, Any> {
        val requestedPid = (args["pid"] as? Number)?.toInt()?.takeIf { it > 0 }
        val command = mutableListOf("logcat", "-c")
        if (requestedPid != null) {
            command.add("--pid=$requestedPid")
        }

        return try {
            val process = ProcessBuilder(command)
                .redirectErrorStream(true)
                .start()
            val errorOutput = process.inputStream.bufferedReader(StandardCharsets.UTF_8).use { it.readText() }
            val finished = process.waitFor(5, TimeUnit.SECONDS)
            if (!finished) {
                process.destroyForcibly()
                return mapOf<String, Any>(
                    "success" to false,
                    "error" to (errorOutput.trim().ifEmpty { "Timed out clearing logcat." })
                )
            }
            mapOf<String, Any>(
                "success" to (process.exitValue() == 0),
                "error" to errorOutput.trim()
            )
        } catch (e: Exception) {
            mapOf(
                "success" to false,
                "error" to (e.message ?: e.javaClass.simpleName)
            )
        }
    }
}
