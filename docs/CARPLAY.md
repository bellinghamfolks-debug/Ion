# الشاشة في السيارة (CarPlay)

الشيفرة جاهزة وتُصرَّف مع التطبيق (`ios/Mihrab/CarPlay/CarPlaySceneDelegate.swift`)، لكنها **لا تعمل** حتى تمنح Apple الإذن لحساب المطور. أزرار التلاوة في شاشة القفل تظهر في السيارة من الآن دون هذا الإذن.

## الطلب

من https://developer.apple.com/contact/carplay/ اختر Audio App، واكتب:

> Mihrab is a free Quran and prayer-times app. In CarPlay it offers audio only: the list of surahs, playback of the user's chosen reciter through the system Now Playing screen, and today's prayer times as a short read-only list. It shows no scripture text while driving.

## بعد الموافقة: إضافتان في `ios/project.yml`

في `entitlements` لهدف Mihrab:

```yaml
com.apple.developer.carplay-audio: true
```

وفي `UIApplicationSceneManifest`:

```yaml
UISceneConfigurations:
  CPTemplateApplicationSceneSessionRoleApplication:
    - UISceneClassName: CPTemplateApplicationScene
      UISceneConfigurationName: CarPlay
      UISceneDelegateClassName: $(PRODUCT_MODULE_NAME).CarPlaySceneDelegate
```

ثم جرّبه في المحاكي: I/O، ثم External Displays، ثم CarPlay.
