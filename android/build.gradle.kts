allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// AGP 9 ya no toma el namespace de la etiqueta `package` del AndroidManifest y
// exige que cada módulo lo declare en su build.gradle. Los plugins viejos no lo
// hacen —flutter_native_timezone 2.0.0 (SPEC 24) es el único aquí— y el build
// truena con "Namespace not specified". Se lo inyectamos en automático: se lee
// el package del manifest propio del plugin y, si no traía uno, se deriva de la
// ruta del módulo. El valor real del plugin, si llega a declararlo, siempre gana.
fun ponerNamespaceSiFalta(proyecto: Project) {
    val extension = proyecto.extensions.findByName("android") ?: return
    val metodos = extension.javaClass.methods
    val actual = metodos.find { it.name == "getNamespace" && it.parameterCount == 0 }
        ?.invoke(extension)
    if (actual != null) return

    val manifest = proyecto.file("src/main/AndroidManifest.xml")
    val delManifest = manifest.takeIf { it.exists() }
        ?.let { Regex("package=\"([^\"]+)\"").find(it.readText())?.groupValues?.get(1) }
    val namespace = delManifest
        ?: "com.example." + proyecto.path
            .removePrefix(":")
            .replace(':', '.')
            .replace(Regex("[^A-Za-z0-9.]"), "_")

    metodos.find { it.name == "setNamespace" && it.parameterCount == 1 }
        ?.invoke(extension, namespace)
    proyecto.logger.info("Namespace inyectado en ${proyecto.path}: $namespace")
}

subprojects {
    // En cuanto el plugin aplica com.android.library, y —respaldo— al terminar de
    // configurarse, antes de que AGP cree las variantes.
    plugins.withId("com.android.library") { ponerNamespaceSiFalta(project) }
    afterEvaluate { ponerNamespaceSiFalta(project) }
}

// flutter_native_timezone aplica el Kotlin Gradle Plugin por su cuenta y no declara
// jvmTarget: Kotlin compila a la JVM que corre Gradle (25) mientras AGP 9 compila el
// Java del módulo a 11, y el build truena con "Inconsistent JVM Target Compatibility
// Between Java and Kotlin Tasks". Se pone el jvmTarget de cada tarea de Kotlin
// exactamente sobre el target de Java de su módulo, una vez que AGP ya configuró las
// tareas y antes de que se ejecute alguna. El reflection es a propósito: así este
// script no depende de la versión del Kotlin Gradle Plugin que aplique el plugin.
fun alinearJvmTargetDeKotlin(proyectos: Set<Project>) {
    proyectos.forEach { proyecto ->
        val javaTarget = proyecto.tasks
            .withType(org.gradle.api.tasks.compile.JavaCompile::class.java)
            .firstOrNull()
            ?.targetCompatibility
        if (javaTarget.isNullOrBlank()) return@forEach

        val nombreConstante = "JVM_" +
            (if (javaTarget.contains('.')) javaTarget.replace('.', '_') else javaTarget)

        proyecto.tasks.forEach { tarea ->
            val opciones = runCatching {
                tarea.javaClass.getMethod("getCompilerOptions").invoke(tarea)
            }.getOrNull() ?: return@forEach
            val propiedad = runCatching {
                opciones.javaClass.getMethod("getJvmTarget").invoke(opciones)
            }.getOrNull() as? org.gradle.api.provider.Property<Any> ?: return@forEach

            val enumJvmTarget = tarea.javaClass.classLoader
                .loadClass("org.jetbrains.kotlin.gradle.dsl.JvmTarget")
            val valor = (enumJvmTarget.enumConstants as Array<*>)
                .filterIsInstance<Enum<*>>()
                .firstOrNull { it.name == nombreConstante } ?: return@forEach

            propiedad.set(valor)
            proyecto.logger.info("jvmTarget de ${proyecto.path}:${tarea.name} -> $javaTarget")
        }
    }
}

val proyectosDelBuild = subprojects
gradle.projectsEvaluated { alinearJvmTargetDeKotlin(proyectosDelBuild) }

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

																																																																																																																																																																																																																																																																										tasks.register<Exec>("startApi") { workingDir = rootProject.projectDir; val os = org.gradle.internal.os.OperatingSystem.current(); if (os.isWindows) { commandLine("cmd", "/c", "start", "", "cmd", "/k", "node", "service") } else { commandLine("sh", "-c", "nohup node service >/dev/null 2>&1 &") } }
