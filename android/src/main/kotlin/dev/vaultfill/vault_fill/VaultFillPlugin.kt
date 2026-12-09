package dev.vaultfill.vault_fill

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class VaultFillPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var context: Context? = null
    private var activity: Activity? = null
    private var secure = false
    private var addedFlag = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "vault_fill").also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        context = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        applySecure()
    }

    override fun onDetachedFromActivityForConfigChanges() {
        clearSecure()
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        applySecure()
    }

    override fun onDetachedFromActivity() {
        clearSecure()
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setSecure" -> {
                secure = call.arguments as? Boolean ?: false
                if (secure) applySecure() else clearSecure()
                result.success(null)
            }
            "isCaptured" -> result.success(false)
            "copyText" -> result.success(copyText(call))
            "hasInstallMarker" -> {
                val file = markerFile(call) ?: return result.success(null)
                result.success(file.exists())
            }
            "setInstallMarker" -> {
                val file = markerFile(call) ?: return result.success(null)
                try {
                    file.createNewFile()
                    result.success(null)
                } catch (error: Exception) {
                    result.error("marker", "The install marker could not be written.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun applySecure() {
        val window = activity?.window ?: return
        if (!secure || addedFlag) return
        val alreadySet =
            window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0
        if (!alreadySet) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            addedFlag = true
        }
    }

    private fun clearSecure() {
        if (!addedFlag) return
        activity?.window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        addedFlag = false
    }

    private fun copyText(call: MethodCall): Boolean {
        val text = call.argument<String>("text") ?: return false
        val sensitive = call.argument<Boolean>("sensitive") ?: false
        val manager =
            context?.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                ?: return false
        val clip = ClipData.newPlainText("", text)
        if (sensitive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            clip.description.extras = PersistableBundle().apply {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            }
        }
        manager.setPrimaryClip(clip)
        return true
    }

    private fun markerFile(call: MethodCall): File? {
        val name = call.arguments as? String ?: return null
        if (!name.matches(Regex("[0-9a-f]{64}"))) return null
        val directory = context?.noBackupFilesDir ?: return null
        return File(directory, "vault_fill_installed_$name")
    }
}
