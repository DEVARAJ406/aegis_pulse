# TensorFlow Lite
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.**

# SQLCipher & Encrypted Storage
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }
-dontwarn net.sqlcipher.**

# Local Auth & Biometric
-keep class androidx.biometric.** { *; }

# AegisPulse Native Engine
-keep class com.aegispulse.zeroauth.** { *; }

# Prevent R8 missing-class warnings for optional crypto/annotation dependencies
-dontwarn javax.annotation.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
