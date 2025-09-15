// lib/i18n/i18n.dart
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:fisilti/providers/locale_provider.dart';

class I18n {
  final String lang; // 'tr' | 'en'
  I18n(this.lang);

  /// Dil değişimini dinlesin diye watch kullanıyoruz
  static I18n of(BuildContext context) {
    final lp = context.watch<LocaleProvider>();
    return I18n(lp.locale.languageCode);
  }

  // ekle
  static I18n read(BuildContext context) {
    final lp = context.read<LocaleProvider>(); // listen: false
    return I18n(lp.locale.languageCode);
  }

  /// Basit çeviri + {placeholder} desteği
  String t(String key, {Map<String, String>? vars}) {
    final langMap = _dict[lang] ?? _dict['tr']!;
    String text = langMap[key] ?? key;
    if (vars != null && vars.isNotEmpty) {
      vars.forEach((k, v) {
        text = text.replaceAll('{${k}}', v);
      });
    }
    return text;
  }

  static const Map<String, Map<String, String>> _dict = {
    /* ============================== TÜRKÇE ============================== */
    'tr': {
      // ---- Common ----
      'common.ok': 'Tamam',
      'common.cancel': 'İptal',
      'dialog.close': 'Kapat',

      // ✅ Genel boş liste mesajı (eklendi)
      'empty_list': 'Henüz {title} yok.',

      // ---- Settings ----
      'settings.title': 'Ayarlar',
      'settings.section.account': 'Hesap',
      'settings.section.prefs': 'Tercihler',
      'settings.section.legal': 'Hakkında & Yasal',
      'settings.section.danger': 'Tehlikeli Bölge',

      'settings.profile.loading': 'Profil yükleniyor...',
      'settings.profile.title': 'Profil',
      'settings.profile.subtitle': 'Ad, takma ad ve e-posta',

      'settings.reset.title': 'Şifre sıfırla',
      'settings.reset.subtitle': 'E-posta ile sıfırlama bağlantısı gönder',

      'settings.logout': 'Çıkış yap',
      'settings.assistant': 'Chat Asistanı',

      'settings.lang.title': 'Dil',
      'settings.lang.tr': 'Türkçe',
      'settings.lang.en': 'English',

      'settings.version': 'Sürüm',
      'settings.privacy': 'Gizlilik Politikası',
      'settings.terms': 'Kullanım Şartları',
      'settings.support': 'Destek',
      'settings.oss': 'Açık kaynak lisansları',

      'settings.delete.title': 'Hesabı Sil',
      'settings.delete.subtitle': 'Hesabın ve verilerin kalıcı olarak silinir',

      // Settings toasts
      'toast.noSession': 'Oturum bulunamadı.',
      'toast.deleted': 'Hesabın silindi.',
      'toast.linkOpenFail': 'Bağlantı açılamadı.',

      // ---- Auth / Login ----
      'auth.fields.email': 'E-posta',
      'auth.fields.password': 'Şifre',

      'auth.placeholders.email': 'ornek@mail.com',
      'auth.placeholders.passwordDots': '••••••••',

      'auth.login.welcomeBack': 'Tekrar hoş geldin 👋',
      'auth.login.subtitle': 'Hesabına giriş yap ve fısıltılara karış.',
      'auth.login.rememberMe': 'Beni hatırla',
      'auth.login.forgotPassword': 'Şifremi unuttum',
      'auth.login.loading': 'Giriş yapılıyor...',
      'auth.login.button': 'Giriş Yap',
      'auth.login.noAccount': 'Hesabın yok mu? ',
      'auth.login.register': 'Kayıt Ol',
      'auth.login.headerSubtitle': 'Hesabına giriş yap',

      'auth.login.errors.emptyFields': 'E-posta ve şifreyi doldurun.',
      'auth.login.errors.invalidCredential': 'E-posta ya da şifre hatalı.',
      'auth.login.errors.wrongPassword': 'Şifre hatalı.',
      'auth.login.errors.generic': 'Giriş yapılamadı. Lütfen tekrar deneyin.',
      'auth.login.errors.unknown': 'Hata: {err}',

      'auth.login.banned.title': 'Erişim Engellendi',
      'auth.login.banned.content':
          'Bu hesap sistem tarafından engellenmiştir. Giriş yapamazsınız.',
      'auth.login.deleted.title': 'Kullanıcı Bulunamadı',
      'auth.login.deleted.content':
          'Bu kullanıcı hesabı silinmiş olabilir. Giriş yapamazsınız.',

      // ---- Auth / Register ----
      'auth.register.title': 'Hesabını oluştur',
      'auth.register.welcome': 'Hoş geldin 👋',
      'auth.register.subtitle': 'Kısa bir form ile hemen aramıza katıl.',
      'auth.register.nickname': 'Takma isim',
      'auth.register.firstName': 'Ad',
      'auth.register.lastName': 'Soyad',
      'auth.register.email': 'E-posta',
      'auth.register.password': 'Şifre',
      'auth.register.placeholder.email': 'ornek@mail.com',
      'auth.register.placeholder.password': '••••••••',
      'auth.register.anonymous': 'Anonim olarak kaydolmak istiyorum',
      'auth.register.button': 'Kayıt Ol',

      'auth.register.errors.empty': 'Lütfen tüm zorunlu alanları doldurun.',
      'auth.register.errors.weakPassword': 'Şifre çok zayıf.',
      'auth.register.errors.emailInUse': 'Bu e-posta zaten kullanılıyor.',
      'auth.register.errors.invalidEmail': 'Geçersiz e-posta adresi.',
      'auth.register.errors.generic': 'Kayıt başarısız. Lütfen tekrar deneyin.',
      'auth.register.errors.unknown': 'Hata: {err}',

      // ---- Home / Feed ----
      'home.title': 'Tılsım',
      // Sekme anahtarları tekil isimle (home.tab.*)
      'home.tab.newest': 'En Yeniler',
      'home.tab.mostLiked': 'En Beğenilen',
      'home.tab.following': 'Takip',
      'home.tab.categories': 'Kategoriler',
      'home.filter.clear': 'Filtreyi Temizle',

      // Eski adlarla da kalsın (uyumluluk)
      'home.tabs.newest': 'En Yeniler',
      'home.tabs.top': 'En Beğenilen',
      'home.tabs.following': 'Takip',
      'home.filters.categories': 'Kategoriler',

      'home.cat.general': 'GENEL',
      'home.cat.funny': 'KOMİK',
      'home.cat.fantasy': 'FANTEZİ',

      'home.actions.like': 'Beğeni',
      'home.actions.comment': 'Yorum',

      // Bottom nav
      'nav.home': 'Ana Sayfa',
      'nav.search': 'Ara',
      'nav.add': 'Ekle',
      'nav.profile': 'Hesabım',

      // Feed boş/uyarı
      'feed.empty.followingNone': 'Henüz takip edilen kullanıcı yok.',
      'feed.empty.followingNoPosts': 'Takip ettiklerinizin henüz hikayesi yok.',
      'feed.empty.categoryNone': "'{cat}' kategorisinde henüz hikaye yok.",
      'feed.empty.none': 'Henüz hiç hikaye yok.',

      // Yorumlar / Beğenenler
      'comments.title': 'Yorumlar',
      'comments.empty': 'Henüz yorum yok.',
      'comments.placeholder': 'Yorum yaz...',
      'likes.title': 'Beğenenler',
      'likes.empty': 'Henüz beğeni yok.',

      // Snackbars
      'snack.loginRequired.like': 'Beğenmek için giriş yapın.',
      'snack.loginRequired.comment': 'Yorum için giriş yapın.',
      'snack.loginRequired.profile': 'Bu sayfaya erişmek için giriş yapın.',

      // Relative time
      'time.justNow': 'Az önce',
      'time.minutesAgo': '{n} dk önce',
      'time.hoursAgo': '{n} saat önce',
      'time.daysAgo': '{n} gün önce',

      // Search / Random story
      'common.anonymous': 'Anonim',
      'search.hint': 'Kullanıcı takma adına göre ara...',
      'search.emptyPrompt': 'Kullanıcı aramak için yukarıdaki kutuyu kullanın.',
      'search.noUser': 'Kullanıcı bulunamadı.',
      'search.openProfileTooltip': 'Profili aç',
      'search.userMissing': 'Kullanıcı bulunamadı.',
      'search.random.title': 'Rastgele Hikaye',
      'search.random.cta': 'Rastgele Hikaye Öner',
      'search.random.loadError': 'Hikaye yüklenirken bir hata oluştu.',
      'search.random.notFound': 'Rastgele hikaye bulunamadı.',
      'search.random.noContent': 'İçerik yok',
      'search.random.openProfile': 'Profiline Git',
      'search.comments.count': '{n} yorum',

      // Add story
      'add.title': 'Hikaye Ekle',
      'add.section.share': 'Hikayeni paylaş:',
      'add.placeholder.story': 'Bir şeyler yaz...',
      'add.section.category': 'Kategori Seç:',
      'add.buttons.post': 'Paylaş',
      'add.buttons.posting': 'Paylaşılıyor...',
      'add.story.fillAll': 'Lütfen hikaye ve kategori girin.',
      'add.errors.server': 'Sunucu hatası. Lütfen tekrar deneyin.',
      'add.moderation.title': 'İçerik Uygunsuz',
      'add.moderation.desc':
          'Hikayeniz kurallara uygun değil. Aşağıdaki öneriyi kullanmak ister misiniz?',
      'add.moderation.useThis': 'Bu metni kullan',
      'add.moderation.flagged': 'Uygunsuz bulunan kategoriler:',
      'cat.general': 'Genel',
      'cat.love': 'Aşk',
      'cat.funny': 'Komik',
      'cat.sad': 'Hüzünlü',
      'cat.fantasy': 'Fantezi',
      'cat.firstTime': 'İlk Kez',
      'cat.breakup': 'Ayrılık',
      'cat.diary': 'Günlük',

      // ---- Verify Code (Forgot/Reset) ----
      'auth.verify.title': 'Doğrulama Kodu',
      'auth.verify.subtitle':
          'Şifreni sıfırlamak için\n{email} adresine gönderilen 6 haneli kodu gir.',
      'auth.verify.codeLabel': 'Doğrulama kodu',
      'auth.verify.codePlaceholder': '______',
      'auth.verify.countdown': 'Kalan süre: {n} sn',
      'auth.verify.countdownExpired': 'Süre doldu.',
      'auth.verify.button': 'Kodu Doğrula',
      'auth.verify.resend': 'Tekrar gönder',
      'auth.verify.resendIn': 'Tekrar gönder ({n}sn)',
      'auth.verify.resent': 'Yeni doğrulama kodu gönderildi.',
      'auth.verify.resendError': 'Yeni kod gönderilirken bir hata oluştu.',
      'auth.verify.expired':
          'Doğrulama kodu süresi doldu. Lütfen yeni bir kod isteyin.',
      'auth.verify.enterCode': 'Lütfen doğrulama kodunu girin.',
      'auth.verify.wrongCode': 'Hatalı doğrulama kodu.',
      'auth.verify.genericError': 'Bir hata oluştu, lütfen tekrar deneyin.',

      // ---- Update Password ----
      'auth.update.title': 'Yeni Şifre Oluştur',
      'auth.update.subtitle': 'Güçlü bir şifre belirleyip onaylayın.',
      'auth.update.newPassword': 'Yeni Şifre',
      'auth.update.newPasswordAgain': 'Yeni Şifre (Tekrar)',
      'auth.update.button': 'Şifreyi Güncelle',
      'auth.update.tip':
          'İpucu: En az bir büyük harf, sayı ve sembol kullanın.',
      'auth.update.strength': 'Şifre Gücü',
      'auth.update.strength.weak': 'Zayıf',
      'auth.update.strength.medium': 'Orta',
      'auth.update.strength.strong': 'Güçlü',
      'auth.update.errors.empty': 'Lütfen tüm alanları doldurun.',
      'auth.update.errors.mismatch': 'Şifreler eşleşmiyor.',
      'auth.update.errors.minLength': 'Şifre en az 6 karakter olmalıdır.',
      'auth.update.errors.generic': 'Şifre güncellenemedi.',
      'auth.update.success.title': 'Şifre Güncellendi',
      'auth.update.success.content':
          'Şifreniz başarıyla güncellendi. Lütfen yeni şifrenizle giriş yapın.',
      'auth.update.reauth.title': 'Mevcut Şifre',
      'auth.update.reauth.placeholder': 'Şu anki şifreniz',
      'auth.update.reauth.confirm': 'Doğrula',
      'legal.terms.title': 'Kullanım Şartları',
      'legal.loadError': 'Metin yüklenemedi. Lütfen tekrar deneyin.',
      'story.title': 'Hikaye',
      'story.notFound': 'Hikaye bulunamadı',
      'splash.tagline': "Fısıltılarda ilham al, Tılsım'la  keşfet!",
      // ---- Notifications ----
      'notifications.title': 'Bildirimler',
      'notifications.deleteOneTitle': 'Bildirimi sil?',
      'notifications.deleteOneContent':
          'Bu bildirimi kalıcı olarak sileceksin.',
      'notifications.deleted': 'Bildirim silindi',
      'notifications.noReadToDelete': 'Silinecek okunmuş bildirim yok',
      'notifications.noToDelete': 'Silinecek bildirim yok',
      'notifications.deleteReadTitle': 'Okunmuşları sil?',
      'notifications.deleteAllTitle': 'Tüm bildirimleri sil?',
      'notifications.deleteReadContent': 'Okunmuş {n} bildirimi sileceksin.',
      'notifications.deleteAllContent': 'Tüm ({n}) bildirimi sileceksin.',
      'notifications.readDeleted': 'Okunmuşlar silindi',
      'notifications.allDeleted': 'Tüm bildirimler silindi',
      'notifications.menu.deleteRead': 'Sadece okunmuşları sil',
      'notifications.menu.deleteAll': 'Tümünü sil',
      'notifications.empty': 'Henüz bildirimin yok',
      'notifications.section.last7': 'Son 7 gün',
      'notifications.section.last30': 'Son 30 gün',
      'notifications.section.older': 'Daha Eski',
      'notifications.followRequests': 'Takip İstekleri',
      'notifications.followRequestWants': '{name} seni takip etmek istiyor',
      'notifications.followBack': 'Geri takip et',
      'notifications.following': 'Takiptesin',
      'notifications.actions.confirm': 'Onayla',
      'notifications.actions.delete': 'Sil',

      // Titles/subtitles for types
      'notifications.type.follow': 'seni takip etti',
      'notifications.type.followAccept': 'takip isteğini kabul etti',
      'notifications.type.like': 'hikayeni beğendi',
      'notifications.type.comment': 'hikayene yorum yaptı',
      'notifications.type.default': 'bir şey yaptı',

      'notifications.sub.follow': 'Geri takip etmek ister misin?',
      'notifications.sub.followAccept': 'Artık birbirinizi takip ediyorsunuz.',
      'notifications.sub.like': 'Kalp bıraktı 💚',
      'notifications.sub.comment': 'Yeni bir yorum var 💬',
      // ---- Chat ----
      'chat.error.noSession': 'Oturum açmış kullanıcı bulunamadı.',
      'chat.user.fallbackName': 'Kullanıcı',
      'chat.empty.noMessages': 'Henüz mesaj yok.',
      'chat.input.hint': 'Mesaj yaz...',
      'chat.date.yesterday': 'Dün {time}',
      // ---- Common (varsa eklemeyebilirsin) ----
      'common.delete': 'Sil',
      'common.undo': 'Geri Al',

      // ---- Inbox ----
      'inbox.title': 'Mesajlar',
      'inbox.tooltip.newMessage': 'Yeni Mesaj',
      'inbox.search.hint': 'Sohbetlerde ara...',
      'inbox.error.noSession': 'Kullanıcı oturumu açmamış.',
      'inbox.error.generic': 'Bir hata oluştu: {err}',
      'inbox.username.unknown': 'Bilinmeyen',
      'inbox.username.loading': 'Kullanıcı yükleniyor...',
      'inbox.loading': 'Yükleniyor...',
      'inbox.error.usernameLoad': 'Kullanıcı adı yüklenemedi',
      'inbox.empty.title': 'Henüz bir mesaj yok',
      'inbox.empty.subtitle':
          'Yeni bir sohbet başlatmak için sağ üstteki butona dokun.',
      'inbox.noMessage': 'Mesaj yok',
      'inbox.preview.you': 'Sen',
      'inbox.swipe.hide': 'Benden Sil',
      'inbox.action.hide': 'Benden Sil (Gizle)',
      'inbox.action.deleteForAll': 'Herkesten Sil',
      'inbox.snack.hidden': 'Sohbet gizlendi',
      'inbox.snack.hiddenSelf': 'Sohbet gizlendi (benden)',
      'inbox.snack.deleted': 'Sohbet silindi',
      // ---- Forgot Password ----
      'forgot.title': 'Şifremi Unuttum',
      'forgot.subtitle': 'Kayıtlı e-posta adresine doğrulama kodu gönderelim.',
      'forgot.sendCode': 'Kodu Gönder',
      'forgot.backToLogin': 'Giriş sayfasına geri dön',
      'forgot.tip.checkSpam':
          'Kod gelmediyse spam klasörünü kontrol etmeyi unutma.',
      'forgot.enterEmail': 'Lütfen e-posta adresinizi girin.',
      'forgot.emailNotFound':
          'Bu e-posta adresiyle kayıtlı bir kullanıcı bulunamadı.',
      'forgot.errorGeneric': 'Bir hata oluştu, lütfen tekrar deneyin.',
      'forgot.errorSendEmail': 'Kod e-posta ile gönderilemedi.',
      // ---- Edit Profile ----
      'edit.title': 'Profili Düzenle',
      'edit.labels.firstName': 'Ad',
      'edit.labels.lastName': 'Soyad',
      'edit.labels.displayName': 'Takma ad (uygulamada gözükecek)',
      'edit.hints.firstName': 'Adınız',
      'edit.hints.lastName': 'Soyadınız',
      'edit.hints.displayName': 'Örn. GUR, Selinnn…',
      'edit.validation.max40': 'En fazla 40 karakter',
      'edit.validation.display.required': 'Takma ad zorunludur',
      'edit.validation.display.min2': 'En az 2 karakter',
      'edit.validation.display.max30': 'En fazla 30 karakter',
      'edit.save': 'Kaydet',
      'edit.toast.saved': 'Profil güncellendi',
      'edit.toast.saveFail': 'Kaydedilemedi: {err}',
      'edit.toast.loadFail': 'Profil yüklenemedi: {err}',
      "common.user": "Kullanıcı",
      "common.save": "Kaydet",

      "time.yesterday": "Dün",

      "chat.typing": "yazıyor…",

      "chat.empty.start": "Henüz mesaj yok. İlk mesajı sen gönder.",
      "chat.empty.none": "Henüz mesaj yok.",

      "chat.copy.ok": "Mesaj panoya kopyalandı",

      "chat.actions.copy": "Kopyala",
      "chat.actions.edit": "Düzenle",
      "chat.actions.edit.title": "Mesajı düzenle",
      "chat.actions.edit.placeholder": "Yeni metin…",
      "chat.actions.deleteForMe": "Benden Sil",
      "chat.actions.deleteForAll": "Herkesten Sil",

      "chat.msg.deleted": "Bu mesaj silindi",
      "chat.msg.deletedShort": "Mesaj silindi",
      "chat.msg.edited": "düzenlendi",

      "chat.testPush.ok": "Test bildirimi Firestore’a yazıldı",
      "chat.testPush.err": "Hata: {err}",
      "profile_title": "Profil",
      "settings": "Ayarlar",
      "not_logged_in": "Giriş yapılmamış.",
      "profile_load_failed": "Profil bilgileri yüklenemedi.",
      "user_not_found": "Kullanıcı bulunamadı.",

      "followers": "Takipçi",
      "following": "Takip",
      "edit": "Düzenle",
      "follow": "Takip Et",
      "following_you": "Takiptesin",
      "send_message": "Mesaj Gönder",
      "tab_shared": "Paylaşılan",
      "tab_liked": "Beğenilen",

      "no_shared_story": "Henüz hikaye paylaşılmamış.",
      "no_liked_story": "Henüz beğenilen hikaye yok.",
      "need_login_for_liked": "Beğenilen hikayeler için giriş yapmalısınız.",
      "stories_load_error": "Hikayeler yüklenirken hata: {error}",

      "comments_title": "Yorumlar",
      "no_comment_yet": "Henüz yorum yok.",
      "write_a_comment": "Yorum yaz...",
      "close": "Kapat",
      "cancel": "İptal",
      "save": "Kaydet",

      "likes_title": "Beğenenler",
      "no_likes_yet": "Henüz beğeni yok.",

      "edit_story": "Hikayeyi Düzenle",
      "edit_story_hint": "Yeni içerik girin",
      "story_updated": "Hikaye güncellendi",
      "story_deleted": "Hikaye silindi",

      "edit_profile": "Profili Düzenle",
      "nickname": "Takma Ad",
      "profile_image_updated": "Profil resmi güncellendi.",
      "profile_image_update_failed": "Profil resmi güncellenemedi: {error}",

      "follow_started": "{name} adlı kişiyi takip ettiniz.",
      "follow_stopped": "{name} adlı kişiyi takibi bıraktınız.",

      "confirm_remove_follower_title": "Takipçiyi kaldır?",
      "confirm_unfollow_title": "Takipten çık?",
      "confirm_remove_follower_desc": "\"{name}\" artık seni takip edemeyecek.",
      "confirm_unfollow_desc": "\"{name}\" kişisini takip etmeyi bırakacaksın.",
      "remove": "Kaldır",
      "unfollow": "Çık",
      "removed_ok": "\"{name}\" kaldırıldı.",
      "unfollowed_ok": "\"{name}\" takipten çıkarıldı.",
      "operation_failed": "İşlem başarısız: {error}",

      "category_general": "Genel",

      "time_just_now": "Az önce",
      "time_minutes_ago": "{minutes} dk önce",
      "time_hours_ago": "{hours} saat önce",
      "time_days_ago": "{days} gün önce",
      // Chat ekranıyla ortak

      // --- UGC / Report ---
      'report.title': 'Şikâyet Et',
      'report.reason': 'Sebep',
      'report.noteOptional': 'Açıklama (opsiyonel)',
      'report.reason.spam': 'Spam',
      'report.reason.abuse': 'Küfür/Hakaret',
      'report.reason.hate': 'Nefret Söylemi',
      'report.reason.nudity': 'Cinsel İçerik',
      'report.reason.other': 'Diğer',
      'report.send': 'Gönder',
      'report.sent': 'Şikâyetin alındı.',
      'report.failed': 'Şikâyet gönderilemedi.',
      // --- UGC / Block ---
      'ugc.blocked': 'Kullanıcı engellendi.',
      'ugc.unblocked': 'Engel kaldırıldı.',
    },

    /* ============================== ENGLISH ============================== */
    'en': {
      // --- UGC / Report ---
      'report.title': 'Report',
      'report.reason': 'Reason',
      'report.noteOptional': 'Note (optional)',
      'report.reason.spam': 'Spam',
      'report.reason.abuse': 'Abuse/Insult',
      'report.reason.hate': 'Hate Speech',
      'report.reason.nudity': 'Sexual Content',
      'report.reason.other': 'Other',
      'report.send': 'Send',
      'report.sent': 'Your report has been received.',
      'report.failed': 'Failed to send report.',
      // --- UGC / Block ---
      'ugc.blocked': 'User blocked.',
      'ugc.unblocked': 'Unblocked.',
      "profile_title": "Profile",
      "settings": "Settings",
      "not_logged_in": "Not signed in.",
      "profile_load_failed": "Profile info could not be loaded.",
      "user_not_found": "User not found.",

      "followers": "Followers",
      "following": "Following",
      "edit": "Edit",
      "follow": "Follow",
      "following_you": "Following",
      "send_message": "Send Message",
      "tab_shared": "Shared",
      "tab_liked": "Liked",

      "no_shared_story": "No story shared yet.",
      "no_liked_story": "No liked stories yet.",
      "need_login_for_liked": "You must sign in to view liked stories.",
      "stories_load_error": "Error while loading stories: {error}",

      "comments_title": "Comments",
      "no_comment_yet": "No comments yet.",
      "write_a_comment": "Write a comment...",
      "close": "Close",
      "cancel": "Cancel",
      "save": "Save",

      "likes_title": "Liked by",
      "no_likes_yet": "No likes yet.",

      "edit_story": "Edit Story",
      "edit_story_hint": "Enter new content",
      "story_updated": "Story updated",
      "story_deleted": "Story deleted",

      "edit_profile": "Edit Profile",
      "nickname": "Nickname",
      "profile_image_updated": "Profile photo updated.",
      "profile_image_update_failed":
          "Profile photo could not be updated: {error}",

      "follow_started": "You started following {name}.",
      "follow_stopped": "You unfollowed {name}.",

      "confirm_remove_follower_title": "Remove follower?",
      "confirm_unfollow_title": "Unfollow?",
      "confirm_remove_follower_desc": "\"{name}\" will no longer follow you.",
      "confirm_unfollow_desc": "You will stop following \"{name}\".",
      "remove": "Remove",
      "unfollow": "Unfollow",
      "removed_ok": "\"{name}\" removed.",
      "unfollowed_ok": "\"{name}\" unfollowed.",
      "operation_failed": "Operation failed: {error}",

      "category_general": "General",

      "time_just_now": "Just now",
      "time_minutes_ago": "{minutes} min ago",
      "time_hours_ago": "{hours} h ago",
      "time_days_ago": "{days} d ago",

      // ---- Common ----
      'common.ok': 'OK',
      'common.cancel': 'Cancel',
      'dialog.close': 'Close',

      // ✅ Generic empty list message (added)
      'empty_list': 'No {title} yet.',

      // ---- Settings ----
      'settings.title': 'Settings',
      'settings.section.account': 'Account',
      'settings.section.prefs': 'Preferences',
      'settings.section.legal': 'About & Legal',
      'settings.section.danger': 'Danger Zone',

      'settings.profile.loading': 'Loading profile...',
      'settings.profile.title': 'Profile',
      'settings.profile.subtitle': 'Name, nickname and email',

      'settings.reset.title': 'Reset password',
      'settings.reset.subtitle': 'Send reset link via email',

      'settings.logout': 'Sign out',
      'settings.assistant': 'Chat Assistant',

      'settings.lang.title': 'Language',
      'settings.lang.tr': 'Turkish',
      'settings.lang.en': 'English',

      'settings.version': 'Version',
      'settings.privacy': 'Privacy Policy',
      'settings.terms': 'Terms of Use',
      'settings.support': 'Support',
      'settings.oss': 'Open source licenses',

      'settings.delete.title': 'Delete Account',
      'settings.delete.subtitle':
          'Your account and data will be permanently deleted',

      // Settings toasts
      'toast.noSession': 'No active session.',
      'toast.deleted': 'Your account has been deleted.',
      'toast.linkOpenFail': 'Could not open link.',

      // ---- Auth / Login ----
      'auth.fields.email': 'Email',
      'auth.fields.password': 'Password',

      'auth.placeholders.email': 'name@example.com',
      'auth.placeholders.passwordDots': '••••••••',

      'auth.login.welcomeBack': 'Welcome back 👋',
      'auth.login.subtitle': 'Sign in to your account and join the whispers.',
      'auth.login.rememberMe': 'Remember me',
      'auth.login.forgotPassword': 'Forgot password',
      'auth.login.loading': 'Signing in...',
      'auth.login.button': 'Sign In',
      'auth.login.noAccount': "Don't have an account? ",
      'auth.login.register': 'Sign Up',
      'auth.login.headerSubtitle': 'Sign in to your account',

      'auth.login.errors.emptyFields': 'Please fill in email and password.',
      'auth.login.errors.invalidCredential': 'Email or password is incorrect.',
      'auth.login.errors.wrongPassword': 'Incorrect password.',
      'auth.login.errors.generic': 'Sign-in failed. Please try again.',
      'auth.login.errors.unknown': 'Error: {err}',

      'auth.login.banned.title': 'Access Blocked',
      'auth.login.banned.content':
          'This account has been blocked by the system. You cannot sign in.',
      'auth.login.deleted.title': 'User Not Found',
      'auth.login.deleted.content':
          'This user account may have been deleted. You cannot sign in.',

      // ---- Auth / Register ----
      'auth.register.title': 'Create your account',
      'auth.register.welcome': 'Welcome 👋',
      'auth.register.subtitle': 'Join us in seconds with a short form.',
      'auth.register.nickname': 'Nickname',
      'auth.register.firstName': 'First name',
      'auth.register.lastName': 'Last name',
      'auth.register.email': 'Email',
      'auth.register.password': 'Password',
      'auth.register.placeholder.email': 'name@example.com',
      'auth.register.placeholder.password': '••••••••',
      'auth.register.anonymous': 'I want to sign up as anonymous',
      'auth.register.button': 'Sign Up',

      'auth.register.errors.empty': 'Please fill in all required fields.',
      'auth.register.errors.weakPassword': 'Password is too weak.',
      'auth.register.errors.emailInUse': 'This email is already in use.',
      'auth.register.errors.invalidEmail': 'Invalid email address.',
      'auth.register.errors.generic': 'Sign-up failed. Please try again.',
      'auth.register.errors.unknown': 'Error: {err}',

      // ---- Home / Feed ----
      'home.title': 'Tılsım',
      'home.tab.newest': 'Newest',
      'home.tab.mostLiked': 'Top',
      'home.tab.following': 'Following',
      'home.tab.categories': 'Categories',
      'home.filter.clear': 'Clear Filter',

      // compatibility (if some widgets still read old keys)
      'home.tabs.newest': 'Newest',
      'home.tabs.top': 'Top',
      'home.tabs.following': 'Following',
      'home.filters.categories': 'Categories',

      'home.cat.general': 'GENERAL',
      'home.cat.funny': 'FUNNY',
      'home.cat.fantasy': 'FANTASY',

      'home.actions.like': 'Like',
      'home.actions.comment': 'Comment',

      // Bottom nav
      'nav.home': 'Home',
      'nav.search': 'Search',
      'nav.add': 'Post',
      'nav.profile': 'Profile',

      // Feed empty / warnings
      'feed.empty.followingNone': 'No followed users yet.',
      'feed.empty.followingNoPosts': "People you follow haven't posted yet.",
      'feed.empty.categoryNone': "No stories in '{cat}' yet.",
      'feed.empty.none': 'No stories yet.',

      // Comments / Likes
      'comments.title': 'Comments',
      'comments.empty': 'No comments yet.',
      'comments.placeholder': 'Write a comment...',
      'likes.title': 'Liked by',
      'likes.empty': 'No likes yet.',

      // Snackbars
      'snack.loginRequired.like': 'Sign in to like.',
      'snack.loginRequired.comment': 'Sign in to comment.',
      'snack.loginRequired.profile': 'Sign in to view this page.',

      // Relative time
      'time.justNow': 'Just now',
      'time.minutesAgo': '{n} minutes ago',
      'time.hoursAgo': '{n} hours ago',
      'time.daysAgo': '{n} days ago',

      // Search / Random story
      'common.anonymous': 'Anonymous',
      'search.hint': 'Search by username...',
      'search.emptyPrompt': 'Use the box above to search for users.',
      'search.noUser': 'No users found.',
      'search.openProfileTooltip': 'Open profile',
      'search.userMissing': 'User not found.',
      'search.random.title': 'Random Story',
      'search.random.cta': 'Suggest a Random Story',
      'search.random.loadError': 'An error occurred while loading story.',
      'search.random.notFound': 'No random story found.',
      'search.random.noContent': 'No content',
      'search.random.openProfile': 'Open Profile',
      'search.comments.count': '{n} comments',

      // Add story
      'add.title': 'Add Story',
      'add.section.share': 'Share your story:',
      'add.placeholder.story': 'Write something...',
      'add.section.category': 'Choose a Category:',
      'add.buttons.post': 'Post',
      'add.buttons.posting': 'Posting...',
      'add.story.fillAll': 'Please enter story and pick a category.',
      'add.errors.server': 'Server error. Please try again.',
      'add.moderation.title': 'Inappropriate Content',
      'add.moderation.desc':
          'Your story violates the rules. Would you like to use the suggestion below?',
      'add.moderation.useThis': 'Use this text',
      'add.moderation.flagged': 'Flagged categories:',
      'cat.general': 'General',
      'cat.love': 'Love',
      'cat.funny': 'Funny',
      'cat.sad': 'Sad',
      'cat.fantasy': 'Fantasy',
      'cat.firstTime': 'First Time',
      'cat.breakup': 'Breakup',
      'cat.diary': 'Diary',

      // ---- Verify Code (Forgot/Reset) ----
      'auth.verify.title': 'Verification Code',
      'auth.verify.subtitle':
          'To reset your password,\nenter the 6-digit code sent to {email}.',
      'auth.verify.codeLabel': 'Verification code',
      'auth.verify.codePlaceholder': '______',
      'auth.verify.countdown': 'Time left: {n} s',
      'auth.verify.countdownExpired': 'Time is up.',
      'auth.verify.button': 'Verify Code',
      'auth.verify.resend': 'Resend',
      'auth.verify.resendIn': 'Resend ({n}s)',
      'auth.verify.resent': 'A new verification code has been sent.',
      'auth.verify.resendError': 'An error occurred while resending the code.',
      'auth.verify.expired':
          'The verification code has expired. Please request a new one.',
      'auth.verify.enterCode': 'Please enter the verification code.',
      'auth.verify.wrongCode': 'Incorrect verification code.',
      'auth.verify.genericError': 'Something went wrong. Please try again.',

      // ---- Update Password ----
      'auth.update.title': 'Create New Password',
      'auth.update.subtitle': 'Set a strong password and confirm it.',
      'auth.update.newPassword': 'New Password',
      'auth.update.newPasswordAgain': 'New Password (Again)',
      'auth.update.button': 'Update Password',
      'auth.update.tip':
          'Tip: Use at least one uppercase letter, a number, and a symbol.',
      'auth.update.strength': 'Password Strength',
      'auth.update.strength.weak': 'Weak',
      'auth.update.strength.medium': 'Medium',
      'auth.update.strength.strong': 'Strong',
      'auth.update.errors.empty': 'Please fill in all fields.',
      'auth.update.errors.mismatch': 'Passwords do not match.',
      'auth.update.errors.minLength': 'Password must be at least 6 characters.',
      'auth.update.errors.generic': 'Could not update the password.',
      'auth.update.success.title': 'Password Updated',
      'auth.update.success.content':
          'Your password has been updated. Please sign in with your new password.',
      'auth.update.reauth.title': 'Current Password',
      'auth.update.reauth.placeholder': 'Your current password',
      'auth.update.reauth.confirm': 'Confirm',
      'legal.terms.title': 'Terms of Use',
      'legal.loadError': 'Could not load the text. Please try again.',
      'story.title': 'Story',
      'story.notFound': 'Story not found',
      'splash.tagline': "Find inspiration in whispers—discover with Tılsım!",
      'notifications.title': 'Notifications',
      'notifications.deleteOneTitle': 'Delete notification?',
      'notifications.deleteOneContent':
          'This notification will be permanently deleted.',
      'notifications.deleted': 'Notification deleted',
      'notifications.noReadToDelete': 'No read notifications to delete',
      'notifications.noToDelete': 'No notifications to delete',
      'notifications.deleteReadTitle': 'Delete read notifications?',
      'notifications.deleteAllTitle': 'Delete all notifications?',
      'notifications.deleteReadContent':
          'You will delete {n} read notifications.',
      'notifications.deleteAllContent':
          'You will delete all ({n}) notifications.',
      'notifications.readDeleted': 'Read notifications deleted',
      'notifications.allDeleted': 'All notifications deleted',
      'notifications.menu.deleteRead': 'Delete only read',
      'notifications.menu.deleteAll': 'Delete all',
      'notifications.empty': 'You have no notifications yet',
      'notifications.section.last7': 'Last 7 days',
      'notifications.section.last30': 'Last 30 days',
      'notifications.section.older': 'Older',
      'notifications.followRequests': 'Follow Requests',
      'notifications.followRequestWants': '{name} wants to follow you',
      'notifications.followBack': 'Follow back',
      'notifications.following': 'Following',
      'notifications.actions.confirm': 'Confirm',
      'notifications.actions.delete': 'Delete',

      'notifications.type.follow': 'started following you',
      'notifications.type.followAccept': 'accepted your follow request',
      'notifications.type.like': 'liked your story',
      'notifications.type.comment': 'commented on your story',
      'notifications.type.default': 'did something',

      'notifications.sub.follow': 'Do you want to follow back?',
      'notifications.sub.followAccept': 'You are now following each other.',
      'notifications.sub.like': 'Left a heart 💚',
      'notifications.sub.comment': 'You have a new comment 💬',
      // ---- Chat ----
      'chat.error.noSession': 'No signed-in user found.',
      'chat.user.fallbackName': 'User',
      'chat.empty.noMessages': 'No messages yet.',
      'chat.input.hint': 'Type a message...',
      'chat.date.yesterday': 'Yesterday {time}',
      // ---- Common ----
      'common.delete': 'Delete',
      'common.undo': 'Undo',

      // ---- Inbox ----
      'inbox.title': 'Messages',
      'inbox.tooltip.newMessage': 'New Message',
      'inbox.search.hint': 'Search conversations...',
      'inbox.error.noSession': 'No signed-in user.',
      'inbox.error.generic': 'An error occurred: {err}',
      'inbox.username.unknown': 'Unknown',
      'inbox.username.loading': 'Loading user...',
      'inbox.loading': 'Loading...',
      'inbox.error.usernameLoad': 'Failed to load username',
      'inbox.empty.title': 'No conversations yet',
      'inbox.empty.subtitle':
          'Tap the button at the top-right to start a new chat.',
      'inbox.noMessage': 'No message',
      'inbox.preview.you': 'You',
      'inbox.swipe.hide': 'Hide from me',
      'inbox.action.hide': 'Hide (Just me)',
      'inbox.action.deleteForAll': 'Delete for everyone',
      'inbox.snack.hidden': 'Conversation hidden',
      'inbox.snack.hiddenSelf': 'Conversation hidden (just you)',
      'inbox.snack.deleted': 'Conversation deleted',
      // ---- Forgot Password ----
      'forgot.title': 'Forgot Password',
      'forgot.subtitle':
          'We will send a verification code to your registered email.',
      'forgot.sendCode': 'Send Code',
      'forgot.backToLogin': 'Back to login',
      'forgot.tip.checkSpam':
          "If you don't see the code, check your spam folder.",
      'forgot.enterEmail': 'Please enter your email address.',
      'forgot.emailNotFound': 'No user found with this email address.',
      'forgot.errorGeneric': 'Something went wrong. Please try again.',
      'forgot.errorSendEmail': 'Failed to send code via email.',
      // ---- Edit Profile ----
      'edit.title': 'Edit Profile',
      'edit.labels.firstName': 'First name',
      'edit.labels.lastName': 'Last name',
      'edit.labels.displayName': 'Display name (shown in app)',
      'edit.hints.firstName': 'Your first name',
      'edit.hints.lastName': 'Your last name',
      'edit.hints.displayName': 'e.g. Alex, StarGazer…',
      'edit.validation.max40': 'Maximum 40 characters',
      'edit.validation.display.required': 'Display name is required',
      'edit.validation.display.min2': 'At least 2 characters',
      'edit.validation.display.max30': 'Maximum 30 characters',
      'edit.save': 'Save',
      'edit.toast.saved': 'Profile updated',
      'edit.toast.saveFail': 'Could not save: {err}',
      'edit.toast.loadFail': 'Failed to load profile: {err}',
    },
  };
}
