package com.looped.app

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Adds a method channel for sharing straight into Instagram Stories.
 *
 * This used to be the `social_share` plugin, which is abandoned and no longer
 * compiles. The intent it fired is a stable, documented Instagram API, so the
 * few lines it needs live here instead of pulling in another dependency.
 *
 * Every failure path returns `false` rather than throwing, so the Dart side can
 * fall back to the system share sheet.
 */
class MainActivity : FlutterActivity() {

    private companion object {
        const val CHANNEL = "com.looped.app/instagram"
        const val INSTAGRAM_PACKAGE = "com.instagram.android"
        const val ADD_TO_STORY = "com.instagram.share.ADD_TO_STORY"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isInstagramInstalled" -> result.success(isInstagramInstalled())
                    "shareToStories" -> {
                        val filePath = call.argument<String>("filePath")
                        val facebookAppId = call.argument<String>("facebookAppId")
                        if (filePath == null || facebookAppId.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            result.success(shareToStories(filePath, facebookAppId))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isInstagramInstalled(): Boolean =
        try {
            // Requires the <package android:name="com.instagram.android"/> entry
            // in <queries>; without it this always throws on Android 11+.
            packageManager.getPackageInfo(INSTAGRAM_PACKAGE, 0)
            true
        } catch (e: Exception) {
            false
        }

    private fun shareToStories(filePath: String, facebookAppId: String): Boolean {
        return try {
            val file = File(filePath)
            if (!file.exists()) return false

            // Instagram is a different process, so a file:// path is not
            // readable there — it has to be a content:// URI with a grant.
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file
            )

            val intent = Intent(ADD_TO_STORY).apply {
                setDataAndType(uri, "image/*")
                // Instagram rejects the intent outright without a registered
                // Facebook App ID; that is why AppConfig.facebookAppId being
                // empty short-circuits to the share sheet on the Dart side.
                putExtra("source_application", facebookAppId)
                setPackage(INSTAGRAM_PACKAGE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            grantUriPermission(
                INSTAGRAM_PACKAGE,
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )

            if (intent.resolveActivity(packageManager) == null) return false
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}
