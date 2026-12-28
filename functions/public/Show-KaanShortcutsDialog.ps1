function Show-KaanShortcutsDialog {
    <#
    .SYNOPSIS
        Displays the Turkish keyboard shortcuts and quick usage tips dialog (F1).
    #>
    [CmdletBinding()]
    param()

    if (-not (Get-Command -Name "Show-KaanCustomDialog" -ErrorAction SilentlyContinue)) {
        return
    }

    $guideMessage = @"
<b>Sekme Gezinme</b>
• Ctrl+1 .. Ctrl+8 : Sekmeler arasında doğrudan geçiş
• Alt+U : Uygulamalar   |   Alt+O : Optimizasyon
• Alt+Y : Yapılandırma  |   Alt+G : Güncellemeler
• Alt+W : Windows ISO   |   Alt+A / Alt+D : Ağ & Güvenlik
• Alt+C / Alt+K : İleri Optimizasyon

<b>Arama ve Görünüm</b>
• Ctrl+F veya Ctrl+K : Arama kutusuna odaklan ve metni seç
• Esc : Açık açılır menüyü kapat veya aramayı temizle
• Ctrl + / Ctrl - / Ctrl + Tekerlek : Yazı tipini büyüt / küçült
• Ctrl+0 : Yazı boyutu ölçeğini %100'e sıfırla
• Ctrl+Shift+T : Temalar arasında sırayla geçiş yap (otomatik kaydedilir)

<b>Oturum ve Araçlar</b>
• Ctrl+L : Canlı oturum günlüğünü aç (işlem sürerken de çalışır)
• F1 : Bu kısayol ve ipuçları penceresini aç
• Ctrl+Q : KaanUtil penceresini kapat

<b>Hızlı İpuçları</b>
• Seçtiğiniz tema ve yazı boyutu ölçeği otomatik olarak kaydedilir.
• Üst çubuktaki DryRun anahtarı sistemde değişiklik yapmadan güvenli simülasyon sağlar.
• Alt çubuktaki seçim sayacının üzerine gelerek risk ve yeniden başlatma özetini görebilirsiniz.
"@

    Show-KaanCustomDialog -Title "Klavye Kısayolları & İpuçları" -Message $guideMessage -Width 540 -Height 440 -EnableScroll $true
}
