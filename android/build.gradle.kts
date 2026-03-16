import org.gradle.api.artifacts.repositories.MavenArtifactRepository

private val insecureFlutterRepoPrefix = "http://storage.googleapis.com/"
private val secureFlutterRepoPrefix = "https://storage.googleapis.com/"

fun MavenArtifactRepository.forceSecureFlutterStorage() {
    val repositoryUrl = url.toString()
    if (
        repositoryUrl.startsWith(insecureFlutterRepoPrefix) &&
        repositoryUrl.contains("download.flutter.io")
    ) {
        url = uri(repositoryUrl.replaceFirst(insecureFlutterRepoPrefix, secureFlutterRepoPrefix))
    }
}

buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("com.google.gms:google-services:4.4.0")  // ADD THIS LINE
    }
}

allprojects {
    repositories.whenObjectAdded {
        if (this is MavenArtifactRepository) {
            forceSecureFlutterStorage()
        }
    }
    repositories.withType(MavenArtifactRepository::class.java).configureEach {
        forceSecureFlutterStorage()
    }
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
