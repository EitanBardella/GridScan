# google_mlkit_text_recognition referencia los módulos opcionales de idiomas
# (chino, japonés, coreano, devanagari) que GridScan no incluye: solo latino.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# --- ML Kit Document Scanner (cunning_document_scanner) ----------------------
# El escáner vive en Google Play services: la app solo lleva la API cliente
# (play-services-mlkit-document-scanner), que se comunica con el módulo
# descargado por reflexión/Parcelables. R8 no debe renombrar ni eliminar nada.
-keep class com.google.mlkit.** { *; }
-keep interface com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-keep class com.google.android.gms.mlkit.** { *; }
-dontwarn com.google.android.gms.mlkit.**
-keep class com.google.android.gms.internal.mlkit_vision_document_scanner.** { *; }
-dontwarn com.google.android.gms.internal.mlkit_vision_document_scanner.**
# Tareas, IntentSender y la carga dinámica de módulos de Play services.
-keep class com.google.android.gms.common.moduleinstall.** { *; }
-keep class com.google.android.gms.tasks.** { *; }
-keepnames class * implements android.os.Parcelable
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}

# Plugin Flutter y su escáner de respaldo (DocumentScannerActivity).
-keep class biz.cunning.cunning_document_scanner.** { *; }
-dontwarn biz.cunning.cunning_document_scanner.**

# --- local_auth (carpetas protegidas) ----------------------------------------
# BiometricPrompt instancia su fragmento y callbacks por reflexión.
-keep class io.flutter.plugins.localauth.** { *; }
-keep class androidx.biometric.** { *; }
-dontwarn androidx.biometric.**
-keep class androidx.fragment.app.FragmentActivity { *; }
