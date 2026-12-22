# R8 rules for release builds. Wired in build.gradle.kts with
# proguard-android-optimize.txt. The Flutter Gradle plugin adds the Flutter
# engine's own rules; Firebase, ML Kit and the other plugins ship theirs as
# consumer rules inside their libraries.

# Payment web checkout (Cashfree, Razorpay) talks to its page through a
# JavaScript interface; keep those methods so R8 does not strip them.
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keepattributes JavascriptInterface

# Razorpay Checkout (https://razorpay.com/docs/payments/payment-gateway/android-integration/standard/)
-keepattributes *Annotation*
-dontwarn com.razorpay.**
-keep class com.razorpay.** {*;}
-optimizations !method/inlining/*
-keepclasseswithmembers class * {
  public void onPayment*(...);
}

# The Flutter embedding refers to Play Core for deferred components, which
# this app does not use; without these R8 stops on the missing classes.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# ML Kit text recognition (number plates) refers to the optional Chinese,
# Devanagari, Japanese and Korean models. Only the Latin model is used and
# shipped, so these classes are absent on purpose.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
