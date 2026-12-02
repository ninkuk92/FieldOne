package com.example.field_report_mvp

import java.io.File
import java.nio.file.Files
import java.util.zip.ZipFile

fun main() {
    val base = Files.createTempDirectory("fieldone-backup-test").toFile()
    try {
        val files = File(base, "files").apply { mkdirs() }
        val photo = File(base,"app_flutter/field_report_photos/site.jpg")
        photo.parentFile.mkdirs(); photo.writeBytes(byteArrayOf(1,2,3,4))
        val prefs = File(base,"shared_prefs/FlutterSharedPreferences.xml")
        prefs.parentFile.mkdirs(); prefs.writeText("<map/>")
        val report = File(files,"report.hwpx"); report.writeText("fixture")
        val snapshot = "{\"projects_v1\":\"[]\"}"
        val backup = UpdateBackup.create(base,files,snapshot)
        ZipFile(backup).use { zip ->
            check(zip.getInputStream(zip.getEntry("preferences.json")).reader().readText()==snapshot)
            check(zip.getInputStream(zip.getEntry("app_flutter/field_report_photos/site.jpg")).readBytes().contentEquals(photo.readBytes()))
            check(zip.getInputStream(zip.getEntry("shared_prefs/FlutterSharedPreferences.xml")).reader().readText()=="<map/>")
            check(zip.getInputStream(zip.getEntry("files/report.hwpx")).reader().readText()=="fixture")
        }
        println("PASS: actual ZIP contents, preferences, photo, generated file")
        repeat(4) { UpdateBackup.create(base,files,snapshot) }
        val backupDir = File(files,"fieldone_update_backups")
        check(backupDir.listFiles()!!.count { it.extension=="zip" }==3)
        ZipFile(backupDir.listFiles()!!.first { it.extension=="zip" }).use { zip ->
            check(zip.entries().asSequence().none { it.name.contains("fieldone_update_backups") })
        }
        println("PASS: retention and no recursive backup")
        val before=backupDir.listFiles()!!.map { it.name }.toSet()
        val outside=File(base,"outside.txt").apply { writeText("outside") }
        Files.createSymbolicLink(File(files,"unsafe-link").toPath(),outside.toPath())
        var rejected=false
        try { UpdateBackup.create(base,files,snapshot) } catch (_: IllegalStateException) { rejected=true }
        check(rejected)
        check(backupDir.listFiles()!!.map { it.name }.toSet()==before)
        check(photo.readBytes().contentEquals(byteArrayOf(1,2,3,4)))
        println("PASS: unsafe source rejected, failed partial removed, existing files/backups unchanged")
    } finally { base.deleteRecursively() }
}
