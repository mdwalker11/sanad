allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// توحيد compileSdk على كل وحدات المكتبات (إصلاح فشل بناء 06/12:
// :file_picker مُجمَّع ضد android-34 بينما flutter_plugin_android_lifecycle
// يتطلب 36 — بعد تقييم كل وحدة نرفع compileSdk إلى 36 المثبت محلياً).
subprojects {
    fun bumpCompileSdk(p: Project) {
        if (p.plugins.hasPlugin("com.android.library")) {
            p.extensions.configure<com.android.build.gradle.LibraryExtension> {
                val current = compileSdk
                if (current != null && current < 36) {
                    compileSdk = 36
                }
            }
        }
    }
    if (state.executed) {
        bumpCompileSdk(project)
    } else {
        afterEvaluate { bumpCompileSdk(project) }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
