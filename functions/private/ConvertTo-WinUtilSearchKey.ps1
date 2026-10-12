function ConvertTo-WinUtilSearchKey {
    <#
    .SYNOPSIS
        Folds text for searching: Turkish letters to their plain Latin base, then invariant lower
        case, so "gorev", "görev" and "GÖREV" all find "Görev Çubuğu" and the other way round.

    .DESCRIPTION
        The labels in the configs mix plain ASCII Turkish ("Gorev Cubugu") with real Turkish
        letters ("Kısayol"), and a Turkish keyboard types the letters. Matching the folded forms
        makes the search independent of both. The dotted capital I and the dotless i fold to "i"
        explicitly: culture-aware lower-casing on a Turkish system would otherwise turn "I" into
        the dotless letter, which then matches nothing.

        Only letters change; every other character is kept, so a literal search for "C++" or
        "(x64)" still works.

    .PARAMETER Text
        The text to fold. $null and "" give "".

    .EXAMPLE
        ConvertTo-WinUtilSearchKey "Görev Çubuğu"   # gorev cubugu
    #>
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ""
    }

    # Searches run on the interface thread at every pause in typing and fold the same labels
    # again and again; remembering each result keeps a keystroke to dictionary lookups
    if ($null -eq $script:WinUtilSearchKeyCache) {
        $script:WinUtilSearchKeyCache = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    }
    $cached = $null
    if ($script:WinUtilSearchKeyCache.TryGetValue($Text, [ref]$cached)) {
        return $cached
    }

    # Capital dotted I (U+0130) and plain I first, so lower-casing cannot pick a Turkish rule
    $folded = $Text.Replace([string][char]0x0130, "i").Replace("I", "i").ToLowerInvariant()
    $folded = $folded.Replace([string][char]0x0131, "i")   # dotless i
    $folded = $folded.Replace([string][char]0x00E7, "c")   # c cedilla
    $folded = $folded.Replace([string][char]0x011F, "g")   # soft g
    $folded = $folded.Replace([string][char]0x00F6, "o")   # o umlaut
    $folded = $folded.Replace([string][char]0x015F, "s")   # s cedilla
    $folded = $folded.Replace([string][char]0x00FC, "u")   # u umlaut
    $folded = $folded.Replace([string][char]0x00E2, "a")   # a circumflex
    $folded = $folded.Replace([string][char]0x00EE, "i")   # i circumflex
    $folded = $folded.Replace([string][char]0x00FB, "u")   # u circumflex

    # Bounded: the labels are a few thousand strings; typed search terms must not grow it forever
    if ($script:WinUtilSearchKeyCache.Count -lt 20000) {
        $script:WinUtilSearchKeyCache[$Text] = $folded
    }
    return $folded
}
