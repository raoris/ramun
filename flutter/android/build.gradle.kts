subprojects {
    tasks.matching { it.name.startsWith("lintVital") || it.name == "lintAnalyzeRelease" }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
