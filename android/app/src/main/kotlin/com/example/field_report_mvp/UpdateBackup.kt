package com.example.field_report_mvp

import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/** Internal, local update snapshot. Does not upload, change, or restore survey records. */
internal object UpdateBackup {
    fun create(dataDir: File, filesDir: File, snapshot: String): File {
        require(snapshot.isNotBlank()) { "Missing preferences snapshot" }
        val root = File(filesDir, "fieldone_update_backups")
        check(root.exists() || root.mkdirs()) { "Cannot create backup folder" }
        val partial = File.createTempFile("backup-", ".part", root)
        val target = File(root, "${partial.nameWithoutExtension}.zip")
        try {
            ZipOutputStream(partial.outputStream().buffered()).use { zip ->
                zip.putNextEntry(ZipEntry("preferences.json"))
                zip.write(snapshot.toByteArray(Charsets.UTF_8))
                zip.closeEntry()
                fun addTree(file: File, relative: String, base: File) {
                    if (!file.exists() || file.canonicalFile == root.canonicalFile) return
                    check(file.canonicalPath.startsWith(base.canonicalPath + File.separator) ||
                        file.canonicalFile == base.canonicalFile) { "Unsafe backup path" }
                    if (file.canonicalFile != base.canonicalFile) {
                        check(file.canonicalFile == File(file.parentFile!!.canonicalFile, file.name)) {
                            "Symbolic link in backup source"
                        }
                    }
                    if (file.isDirectory) {
                        val children = file.listFiles() ?: error("Cannot read ${file.name}")
                        children.forEach { addTree(it, "$relative/${it.name}", base) }
                    } else if (file.isFile) {
                        zip.putNextEntry(ZipEntry(relative))
                        file.inputStream().use { it.copyTo(zip) }
                        zip.closeEntry()
                    } else error("Unsupported backup source")
                }
                val docs = File(dataDir, "app_flutter")
                addTree(docs, "app_flutter", docs)
                addTree(filesDir, "files", filesDir)
                val prefs = File(dataDir, "shared_prefs")
                addTree(prefs, "shared_prefs", prefs)
                val db = File(dataDir, "databases")
                addTree(db, "databases", db)
            }
            // Read every entry back before the installer is allowed to run.
            ZipFile(partial).use { zip ->
                check(zip.getEntry("preferences.json") != null) { "Missing preferences entry" }
                val entries = zip.entries()
                val buffer = ByteArray(64 * 1024)
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    val crc = CRC32()
                    var length = 0L
                    zip.getInputStream(entry).use { stream ->
                        while (true) {
                            val count = stream.read(buffer)
                            if (count < 0) break
                            crc.update(buffer, 0, count)
                            length += count
                        }
                    }
                    check(crc.value == entry.crc && length == entry.size) { "Backup CRC mismatch" }
                }
            }
            check(partial.renameTo(target)) { "Cannot finalize backup" }
            // Keep the current snapshot and two prior successful snapshots.
            root.listFiles()?.filter { it != target && it.name.startsWith("backup-") && it.extension == "zip" }
                ?.sortedByDescending { it.lastModified() }?.drop(2)?.forEach { it.delete() }
            // Explicit invariant for the current archive.
            check(target.isFile) { "Backup missing" }
            return target
        } catch (e: Exception) {
            partial.delete()
            throw e
        }
    }
}
