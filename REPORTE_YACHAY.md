# Reporte Yachay: Crash al entrar al chat + plan de acción

**Fecha:** 31/07/2026 · **Revisión:** código actual (branch `main`, commit `83ef23d`) + cambios sin commitear
**Síntoma:** la app abre, se elige área y grado, se entra al chat → se queda con el spinner un rato (10–60 s) → la app muere sin mostrar error.

---

## 1. Qué se revisó

| Archivo | Estado |
|---|---|
| `lib/main.dart`, `lib/screens/download_screen.dart` | OK |
| `lib/screens/seleccion_screen.dart`, `models/`, `widgets/`, `theme/` | OK (UI pura, sin riesgo) |
| `lib/screens/chat_screen.dart` | **Zona del crash** (carga del modelo) |
| `android/app/src/main/kotlin/.../MainActivity.kt` | **Sin commitear** (riesgo para la hackathon) |
| `android/app/build.gradle.kts`, `AndroidManifest.xml` | Cambios del compañero, revisados |
| Plugin `flutter_gemma 0.13.6` (código nativo Android) | Revisado a fondo |
| Modelo `litert-community/gemma-4-E2B-it-litert-lm` (HuggingFace) | Ficha oficial revisada |

`flutter analyze`: **0 issues**.

## 2. Qué cambió el compañero (commit `99ee6e0`)

No cambió el modelo (misma URL `gemma-4-E2B-it.litertlm`, ~2.6 GB). Cambió **cómo se carga**:

1. `chat_screen.dart`: `maxTokens` 1024 → **512**, y backend dinámico GPU/CPU según RAM libre y detección de OpenCL (antes: GPU a ciegas).
2. `MainActivity.kt` (Kotlin): `MethodChannel "yachay/device"` con `availableRamMB` y `hasOpenCL`.
3. `AndroidManifest.xml`: `android:largeHeap="true"` + declaración de `libOpenCL*.so`.
4. `build.gradle.kts`: filtro de ABI `arm64-v8a`.

La intención es correcta, pero tiene fallas que explican el crash (sección 3).

## 3. Causas probables del crash (ordenadas por probabilidad)

El spinner de "cargando" es el nativo `Engine.initialize()` del plugin cargando los 2.6 GB del modelo. La muerte posterior es un **crash nativo (OOM/SIGSEGV) que NO se puede capturar desde Dart**: ni `try/catch` ni la pantalla de error de la app pueden evitarlo. Por eso "crashea" en vez de mostrar un error.

### Causa A (la más probable): OOM nativo al cargar el modelo en RAM insuficiente
- Benchmarks oficiales del modelo (ficha HF, en un **S26 Ultra**): CPU ≈ **1733 MB**, GPU ≈ **676 MB** de memoria de trabajo, aparte de la app (~300–500 MB) y el sistema. En un teléfono de 4–6 GB de RAM, la carga excede la memoria disponible y el **low-memory killer (lmkd) mata el proceso en silencio** → se ve como "crash".
- El chequeo del compañero usa `availMem` (RAM "libre" según Android), que **incluye page cache reclamable**: un teléfono puede reportar 2.5 GB libres cuando solo ~1.2 GB son realmente asignables de un solo golpe. Los umbrales `1900 MB (CPU) / 900 MB (GPU)` **dejan pasar cargas que luego mueren**.
- Además, el umbral de CPU (1900 MB) se compara contra `availMem`, pero la carga necesita 1733 MB **+** la app **+** el sistema → margen casi nulo.

### Causa B: crash nativo del backend GPU con OpenCL "presente pero roto"
- `hasOpenCL()` solo verifica que exista `libOpenCL.so` en el vendor. Muchos equipos de gama baja/media (MediaTek, Mali viejos, Adreno con drivers incompletos) lo traen pero **ML Drift no puede inicializar** → `SIGSEGV` nativo → app muere al instante.
- Si tu cel detecta OpenCL (Causa B) pero la RAM pasa el umbral (Causa A), se intenta GPU y el crash nativo de ML Drift es inmediato. **El catch de Dart no sirve aquí.**

### Causa C: doble modelo en RAM (race en el ciclo de vida)
- En `dispose()` y en `didChangeAppLifecycleState` (pause/resume) se llama `_closeModel()` **sin `await`**.
- En el plugin, `createModel` nativo crea el engine nuevo **antes** de cerrar el viejo (código del plugin, `FlutterGemmaPlugin.kt:128`), y el `onClose` de Dart resetea el singleton **antes** de que el engine nativo se cierre.
- Si entras al chat, vuelves y reentras rápido (o la app se pausa/reanuda durante la carga), quedan **dos engines vivos = ~2× RAM** → OOM garantizado.

### Causa D: re-descarga silenciosa de 2.6 GB
- En `_loadModel`, si `getActiveModel` lanza `StateError`, se llama `installModel().fromNetwork(...)` **dentro del chat, sin progreso**. Si el modelo no está registrado y hay que re-bajarlo, el "cargando" se extiende por minutos (o falla por red). No crashea, pero parece colgado.

### Causa E (riesgo para la hackathon, no para tu cel): código de protección sin commitear
- `MainActivity.kt` (el MethodChannel que mide RAM/OpenCL) y `AGENTS.MD` **están modificados sin commit**. Si alguien clona el repo fresco, el canal no existe → `MissingPluginException` → el fallback devuelve "RAM infinita" → **se intenta CPU siempre** → en un cel de poca RAM = crash por Causa A sin ninguna protección.

## 4. Lo que NO es la causa

- La navegación Selección → Chat y el parseo del JSON: OK (tests pasan).
- `largeHeap="true"` no afecta la memoria nativa del modelo (solo el heap Java) — inofensivo, no ayuda.
- El filtro `arm64-v8a`: correcto (todos los equipos modernos son 64-bit).
- El modelo **es** el mismo que en el commit inicial: no se cambió la URL.

## 5. Plan de acción

### Urgente (hoy, antes de la hackathon)
1. **Commit de `MainActivity.kt` y `AGENTS.MD`** — sin esto, la protección de RAM ni existe en un clone limpio.
2. **Calibrar umbrales con tu cel real**: medir con `adb shell dumpsys meminfo com.example.prueba1` y `/proc/meminfo` tras abrir la app. Recomendación inicial conservadora: CPU solo si `availMem ≥ 3000 MB`; GPU solo si `availMem ≥ 1500 MB` **y** el dispositivo está en una lista blanca (Adreno 7xx/8xx, Mali G7x+ de gama alta). Si no alcanza → pantalla amigable "Memoria insuficiente, cierra apps" (ya existe, pero nunca debe intentar la carga).
3. **Eliminar la carrera de la Causa C**: encolar el `_closeModel()` y esperar su finalización antes de `_initModel()` (ej. un `Future` de "cierre en curso" que se await-ee), tanto en lifecycle como en `dispose`/reentrada.
4. **Quitar el `clearHistory(replayHistory:)` por mensaje**: el `Conversation` de LiteRT-LM ya mantiene el contexto; el replay por cada mensaje re-hace el prefill (pico de RAM + latencia). Enviar solo el mensaje nuevo.
5. **Flag "GPU roto" persistente**: si un intento GPU falla, guardarlo en `SharedPreferences` para no volver a intentar GPU en ese dispositivo. Primera vez se prueba GPU solo si OpenCL **y** RAM ≥ 1500 MB; ante la duda, CPU.

### Si el crash persiste en tu cel (plan B para la demo)
6. **RESTRICCIÓN DEL PROYECTO: solo `gemma-4-e2b-it-qat-mobile-ct` (~2.6 GB).** Prohibido migrar a Gemma 3, Qwen u otras familias. Dos aclaraciones verificadas:
   - El repo de Google `google/gemma-4-E2B-it-qat-mobile-ct` solo expone `model.safetensors` (formato PyTorch, no cargable por LiteRT-LM). La URL actual `litert-community/gemma-4-E2B-it-litert-lm` → `gemma-4-E2B-it.litertlm` **es la misma variante QAT** en el único formato ejecutable por el plugin.
   - Plan B = **perfil agresivo del mismo modelo** en vez de otro modelo: en teléfonos de 4 GB físicos se carga el perfil `low` con **GPU primero** (ML Drift usa ~676 MB vs ~1733 MB de CPU; el write-ahead la apaga si el driver está roto), `maxTokens` 256, prompt compacto y umbrales relajados (1200 MB libres / 3072 MB totales; muchos equipos de 4 GB reportan ~3.6-3.9 GB físicos). Si ni eso alcanza → pantalla de advertencia sin intentar la carga (nunca OOM nativo).
7. Durante la demo: reiniciar el cel antes, cerrar apps, y avisar que la primera carga tarda (el plugin cachea el modelo en `cacheDir`, la 2ª carga baja a 1–2 s).

### Notas
- En producción real, Google recomienda Android AI Core / Gemini Nano para Gemma 4; LiteRT-LM directo es la vía correcta para una demo offline sin dependencias, pero el requisito de RAM es real (1.7 GB CPU / 0.7 GB GPU).
- Rendimiento esperado (ficha oficial, S26 Ultra): CPU 557 tok/s prefill / 47 tok/s decode; GPU 3808 / 52. En un cel de gama media, esperar 5–20 tok/s (respuestas de 50–100 tokens = 5–20 s).

## 6. Resumen en una línea

El crash es un **OOM o SIGSEGV nativo al inicializar el modelo de 2.6 GB** (no capturable desde Dart): los umbrales actuales de RAM son demasiado permisivos, la detección de OpenCL es falsamente positiva, hay una carrera que duplica el modelo en memoria, y la protección ni siquiera está commiteada. Fijar umbrales reales, esperar los closes, y usar write-ahead para la GPU garantiza demo sin crash. Si un cel de 4 GB no alcanza para el perfil standard, se cae al perfil low del mismo Gemma 4 E2B QAT (CPU, 256 tokens) — nunca a otro modelo, por restricción del proyecto.
