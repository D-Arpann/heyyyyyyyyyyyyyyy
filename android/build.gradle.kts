allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

subprojects {
    afterEvaluate {
        val javaTarget =
            tasks.withType<JavaCompile>().firstOrNull()?.targetCompatibility ?: JavaVersion.VERSION_17.toString()
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget.set(
                    if (javaTarget == JavaVersion.VERSION_17.toString()) {
                        org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                    } else {
                        org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
                    }
                )
            }
        }

        // Force outdated plugins (e.g. vosk_flutter_service at API 33)
        // to compileSdk 36 so they satisfy AndroidX 34+ deps.
        if (project.hasProperty("android")) {
            val android = project.extensions.getByName("android")
            if (android is com.android.build.gradle.BaseExtension) {
                if ((android.compileSdkVersion?.removePrefix("android-")?.toIntOrNull() ?: 0) < 36) {
                    android.compileSdkVersion(36)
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
