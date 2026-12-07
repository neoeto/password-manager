package com.example.password_manager

import androidx.core.content.FileProvider

/**
 * Dedicated FileProvider subclass for update APK URIs so it never conflicts with
 * other plugins' FileProvider declarations during manifest merging.
 */
class UpdateFileProvider : FileProvider()
