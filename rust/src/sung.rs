//! How songs say words the dictionary reads another way, such as 身体 as
//! "karada" and not "shintai".

/// One word as the dictionary found it.
pub(crate) struct Word {
    pub surface: String,
    pub pos: String,
    pub kind: String,
    pub reading: String,
    pub sound: String,
}

/// A better reading for one word.
pub(crate) struct Sung {
    pub reading: String,
    /// It is a word of its own, even where the dictionary saw a suffix.
    pub apart: bool,
    /// The next word belongs to it.
    pub takes_next: bool,
}

/// Whether `words[i]` belongs to an expression with one reading only, which
/// uploaded romaji often misreads.
pub(crate) fn set(words: &[Word], i: usize) -> bool {
    let surface = words[i].surface.as_str();
    let before = i.checked_sub(1).map_or("", |j| words[j].surface.as_str());
    let after = words.get(i + 1).map_or("", |w| w.surface.as_str());
    surface.starts_with("愛おし")
        || (surface == "愛" && after.starts_with("おし"))
        || surface == "思い通り"
        || (surface == "思い" && after == "通り")
        || (surface == "通り" && before == "思い")
}

/// The reading to use for `words[i]`, if the dictionary's is not how it is sung.
pub(crate) fn sung(words: &[Word], i: usize) -> Option<Sung> {
    let word = &words[i];
    let surface = word.surface.as_str();
    let reading = word.reading.as_str();
    let back = |n: usize| i.checked_sub(n).map(|j| &words[j]);
    let before = back(1).map_or("", |w| w.surface.as_str());
    let after = words.get(i + 1).map_or("", |w| w.surface.as_str());

    let say = |reading: &str| {
        Some(Sung {
            reading: reading.to_string(),
            apart: false,
            takes_next: false,
        })
    };
    let apart = |reading: &str| {
        Some(Sung {
            reading: reading.to_string(),
            apart: true,
            takes_next: false,
        })
    };
    let joined = |reading: &str| {
        Some(Sung {
            reading: reading.to_string(),
            apart: false,
            takes_next: true,
        })
    };

    // Said this way whatever surrounds them.
    let always = match surface {
        "身体" => "カラダ",
        "只管" => "ヒタスラ",
        "数多" => "アマタ",
        "秋桜" => "コスモス",
        "道標" => "ミチシルベ",
        "貴女" => "アナタ",
        "儘" => "ママ",
        "春風" => "ハルカゼ",
        "雨音" => "アマオト",
        _ => "",
    };
    if !always.is_empty() {
        return say(always);
    }

    match (surface, reading) {
        ("今", "コン") => return say("イマ"),
        // "-kun" only follows a name.
        ("君", "クン") if !back(1).is_some_and(|w| w.kind == "固有名詞") => {
            return apart("キミ")
        }
        // Compounds keep their own reading: 酸性雨 "sanseiu", 蛍光色 "keikoushoku".
        ("雨", "ウ") if !matches!(before, "性" | "酸性" | "暴風" | "雷" | "豪") => {
            return apart("アメ")
        }
        ("色", "ショク") if !matches!(before, "蛍光" | "保護" | "迷彩" | "中間") => {
            return say("イロ")
        }
        ("幸", "コウ") => return apart("サチ"),
        ("他", "タ") => return apart("ホカ"),
        ("傍", "ハタ") => return apart("ソバ"),
        ("間", "マ" | "カン")
            if back(1).is_some_and(|w| w.pos == "連体詞" || w.pos == "形容詞") =>
        {
            return apart("アイダ")
        }
        ("日", "ニチ") if after == "の" => return say("ヒ"),
        ("日", "ビ") if before == "いつか" => return apart("ヒ"),
        // "Throughout": 身体中, and after a place as in 東京中.
        ("中", "チュウ") if matches!(before, "身体" | "一日") => return say("ジュウ"),
        ("中", "チュウ" | "ナカ") if back(1).is_some_and(|w| w.kind == "固有名詞") => {
            return say("ジュウ")
        }
        // 君の側 is "beside you"; 右側 stays "gawa".
        ("側", "ガワ")
            if before == "の"
                && back(2).is_some_and(|w| {
                    ["君", "僕", "私", "貴方", "あなた", "きみ"].contains(&w.surface.as_str())
                }) =>
        {
            return apart("ソバ")
        }
        ("憂い", "ウイ") if before != "物" => return say("ウレイ"),
        ("強い", _) if after == "て" => return say("シイ"),
        ("失", "シツ") if after.starts_with('く') => return joined("ナ"),
        ("愛", "アイ") if after.starts_with("おし") => return joined("イト"),
        ("彷徨", "ホウコウ") if after.starts_with(['う', 'っ', 'い']) => return joined("サマヨ"),
        ("碧", "ヘキ") if after.starts_with('い') => return joined("アオ"),
        ("藻", _) if after.starts_with('掻') => return joined("モ"),
        _ => {}
    }

    // Stems of verbs, whatever their ending.
    let stems = [
        ("歪", "イガ", "ユガ"),
        ("背負", "ショ", "セオ"),
        ("見惚", "ミホ", "ミト"),
        ("被", "コウム", "カブ"),
        ("掻", "カ", "ガ"),
    ];
    for (written, from, to) in stems {
        if surface.starts_with(written) && (written != "掻" || before == "藻") {
            if let Some(rest) = reading.strip_prefix(from) {
                return say(&format!("{to}{rest}"));
            }
        }
    }
    None
}
