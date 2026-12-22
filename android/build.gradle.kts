allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Force a consistent compileSdk across all Android subprojects/plugins.
// Some plugins (e.g. isar_flutter_libs) reference Android 12+ attributes like
// `android:attr/lStar`, which require compiling against a modern SDK.
// isar_flutter_libs 3.1.0+1 also omits AGP namespace; derive it from the plugin group.
subprojects {
    afterEvaluate {
        extensions.findByName("android")?.let { ext ->
            val applied =
                runCatching {
                    ext.javaClass.getMethod("setCompileSdk", Int::class.javaObjectType).invoke(ext, 36)
                    true
                }.getOrDefault(false) ||
                    runCatching {
                        ext.javaClass
                            .getMethod("setCompileSdk", Int::class.javaPrimitiveType)
                            .invoke(ext, 36)
                        true
                    }.getOrDefault(false) ||
                    runCatching {
                        ext.javaClass
                            .getMethod("setCompileSdkVersion", Int::class.javaPrimitiveType)
                            .invoke(ext, 36)
                        true
                    }.getOrDefault(false)
            if (!applied) {
                // Ignore: not an Android project or different DSL.
            }

            val currentNamespace =
                runCatching {
                    ext.javaClass.getMethod("getNamespace").invoke(ext) as? String
                }.getOrNull()
            if (currentNamespace.isNullOrBlank()) {
                val fallback = project.group.toString().ifBlank { "com.mosansoft.${project.name}" }
                runCatching {
                    ext.javaClass.getMethod("setNamespace", String::class.java).invoke(ext, fallback)
                }
            }
        }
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
