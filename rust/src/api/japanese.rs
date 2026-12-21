use std::borrow::Cow;
use std::sync::LazyLock;

use lindera::dictionary::load_dictionary;
use lindera::mode::Mode;
use lindera::segmenter::Segmenter;

use crate::sung::{set, sung, Word};

static SEGMENTER: LazyLock<Segmenter> = LazyLock::new(|| {
    let dictionary = load_dictionary("embedded://ipadic").expect("built-in dictionary");
    Segmenter::new(Mode::Normal, dictionary, None)
});

/// The dictionary reads 二人 as two words, "ni nin". It is said "futari", and
/// 一人 "hitori". Larger numbers such as 十二人 are left alone.
fn count_people(line: &str) -> String {
    let mut out = String::new();
    let mut rest = line;
    let mut before = ' ';
    while let Some(c) = rest.chars().next() {
        let number = before.is_numeric() || "一二三四五六七八九十百千万".contains(before);
        let word = [("二人", "ふたり"), ("一人", "ひとり")]
            .into_iter()
            .find(|(written, _)| rest.starts_with(written));
        match word {
            // 一人前 is "ichininmae".
            Some((written, said)) if !number && !rest[written.len()..].starts_with('前') => {
                out.push_str(said);
                rest = &rest[written.len()..];
                before = '人';
            }
            _ => {
                out.push(c);
                rest = &rest[c.len_utf8()..];
                before = c;
            }
        }
    }
    out
}

/// One word of a line.
pub struct Reading {
    /// Katakana, as the word is read.
    pub text: String,
    /// What is written settles how it is said: kana, or a set expression.
    /// Romaji from elsewhere must not change it.
    pub fixed: bool,
}

const DAYS: [(char, &str); 7] = [
    ('月', "ゲツ"),
    ('火', "カ"),
    ('水', "スイ"),
    ('木', "モク"),
    ('金', "キン"),
    ('土', "ド"),
    ('日', "ニチ"),
];

/// Finds three or more days listed in order, such as 月火水木金 ("getsu ka sui
/// moku kin"), which the dictionary takes for other words. Returns where the
/// list starts and ends, and how it is read.
fn weekdays(line: &str) -> Option<(usize, usize, Vec<Reading>)> {
    let chars: Vec<(usize, char)> = line.char_indices().collect();
    for start in 0..chars.len() {
        let mut run: Vec<usize> = Vec::new();
        for &(_, c) in &chars[start..] {
            match DAYS.iter().position(|(day, _)| *day == c) {
                Some(day) if run.last().is_none_or(|last| (last + 1) % 7 == day) => run.push(day),
                _ => break,
            }
        }
        if run.len() >= 3 {
            let from = chars[start].0;
            let to = chars.get(start + run.len()).map_or(line.len(), |&(i, _)| i);
            let said = run
                .iter()
                .map(|&day| Reading {
                    text: DAYS[day].1.to_string(),
                    fixed: true,
                })
                .collect();
            return Some((from, to, said));
        }
    }
    None
}

/// Kanji and digits can be read more than one way.
fn open(c: char) -> bool {
    matches!(c, '\u{3400}'..='\u{9fff}' | '々') || c.is_numeric()
}

/// Splits a Japanese line into words, each with how it is read.
/// Words the dictionary does not know come back unchanged.
#[flutter_rust_bridge::frb(sync)]
pub fn japanese_words(line: String) -> Vec<Reading> {
    if let Some((from, to, said)) = weekdays(&line) {
        let mut words = japanese_words(line[..from].to_string());
        words.extend(said);
        words.extend(japanese_words(line[to..].to_string()));
        return words;
    }
    let line = count_people(&line);
    let Ok(mut tokens) = SEGMENTER.segment(Cow::Borrowed(line.as_str())) else {
        return Vec::new();
    };

    let found: Vec<Word> = tokens
        .iter_mut()
        .map(|token| {
            let surface = token.surface.to_string();
            // IPADIC: [0] part of speech, [1] subtype, [7] reading, [8] sound.
            let details = token.details();
            let field = |i: usize| details.get(i).copied().filter(|v| *v != "*");
            let reading = field(7).unwrap_or(&surface).to_string();
            Word {
                pos: field(0).unwrap_or("").to_string(),
                kind: field(1).unwrap_or("").to_string(),
                sound: field(8).unwrap_or(&reading).to_string(),
                reading,
                surface,
            }
        })
        .collect();

    let mut words: Vec<Reading> = Vec::new();
    let mut previous = "";
    let mut joining = false;
    for (i, word) in found.iter().enumerate() {
        let surface = word.surface.as_str();
        if surface.trim().is_empty() {
            previous = "";
            joining = false;
            continue;
        }
        let pos = word.pos.as_str();
        let kind = word.kind.as_str();
        // The particles は and へ are sung "wa" and "e".
        let particle = pos == "助詞" && surface.contains(['は', 'へ']);
        let spoken = particle || (word.reading.ends_with('ハ') && word.sound.ends_with('ワ'));
        let better = sung(&found, i);
        let text = match &better {
            Some(better) => better.reading.as_str(),
            None if spoken => &word.sound,
            None => &word.reading,
        };

        // Verb and adjective endings belong to the word before them.
        let inflected = matches!(previous, "動詞" | "形容詞" | "助動詞");
        let ending = pos == "記号"
            || kind == "接尾"
            || (inflected && pos == "助動詞" && surface != "です")
            || (inflected && kind == "接続助詞" && matches!(surface, "て" | "で" | "ば"))
            || (inflected
                && kind == "非自立"
                && ["て", "で", "ちゃ", "じゃ"].iter().any(|s| surface.starts_with(s)));
        let apart = better.as_ref().is_some_and(|b| b.apart);
        let fixed = set(&found, i) || !surface.chars().any(open);

        match words.last_mut() {
            // A word cut after a small っ is not finished.
            Some(last)
                if joining
                    || last.text.ends_with(['ッ', 'っ'])
                    || (ending && !apart && !previous.is_empty()) =>
            {
                last.text.push_str(text);
                last.fixed &= fixed;
            }
            _ => words.push(Reading {
                text: text.to_string(),
                fixed,
            }),
        }
        joining = better.as_ref().is_some_and(|b| b.takes_next);
        previous = pos;
    }
    words
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(line: &str) -> Vec<String> {
        japanese_words(line.to_string())
            .into_iter()
            .map(|w| w.text)
            .collect()
    }

    fn fixed(line: &str) -> Vec<bool> {
        japanese_words(line.to_string())
            .into_iter()
            .map(|w| w.fixed)
            .collect()
    }

    #[test]
    fn reads_listed_weekdays_one_by_one() {
        assert_eq!(read("月火水木金").join(" "), "ゲツ カ スイ モク キン");
        assert_eq!(fixed("月火水木金"), [true; 5]);
        assert_eq!(read("月火水の空").join(" "), "ゲツ カ スイ ノ ソラ");
        assert_ne!(read("土日").join(" "), "ド ニチ");
    }

    #[test]
    fn says_which_words_the_writing_settles() {
        assert_eq!(fixed("君はここ"), [false, true, true]);
        assert_eq!(fixed("強いんだ"), [false, true, true]);
        assert_eq!(fixed("愛おしい"), [true]);
        assert_eq!(fixed("思い通り"), [true]);
    }

    #[test]
    fn reads_kanji_word_by_word() {
        assert_eq!(read("音楽を聴く"), ["オンガク", "ヲ", "キク"]);
        assert_eq!(read("私は学生です"), ["ワタシ", "ワ", "ガクセイ", "デス"]);
    }

    #[test]
    fn keeps_verb_endings_together() {
        assert_eq!(read("空を見上げて"), ["ソラ", "ヲ", "ミアゲテ"]);
        assert_eq!(read("行きました"), ["イキマシタ"]);
    }

    #[test]
    fn counts_people_as_spoken() {
        assert!(["ふたり", "フタリ"].contains(&read("二人")[0].as_str()));
        assert_eq!(count_people("二人と一人"), "ふたりとひとり");
        assert_eq!(count_people("十二人の一人前"), "十二人の一人前");
    }

    #[test]
    fn reads_words_the_way_songs_say_them() {
        for (line, said) in [
            ("今夢を", "イマ ユメ ヲ"),
            ("今君に", "イマ キミ ニ"),
            ("のち雨", "ノチ アメ"),
            ("身体中", "カラダジュウ"),
            ("幸あれ", "サチ アレ"),
            ("他の", "ホカ ノ"),
            ("君の傍", "キミ ノ ソバ"),
            ("君の側", "キミ ノ ソバ"),
            ("右側", "ミギガワ"),
            ("長い間", "ナガイ アイダ"),
            ("失くした", "ナクシタ"),
            ("強いて", "シイテ"),
            ("君という", "キミ トイウ"),
            ("一人ぼっち", "ヒトリ ボッチ"),
            ("背負い込んで", "セオイコンデ"),
            ("歪んだ", "ユガンダ"),
            ("彷徨う", "サマヨウ"),
            ("愛おしい", "イトオシイ"),
            ("見惚れて", "ミトレテ"),
            ("日の光", "ヒ ノ ヒカリ"),
            ("藻掻いて", "モガイテ"),
            ("被る", "カブル"),
            ("君は", "キミ ワ"),
            ("東京中", "トウキョウ ジュウ"),
            ("酸性雨", "サンセイウ"),
            ("蛍光色", "ケイコウショク"),
            ("思い通り", "オモイドオリ"),
        ] {
            assert_eq!(read(line).join(" "), said, "{line}");
        }
    }

    #[test]
    fn handles_greetings_spaces_and_latin() {
        assert_eq!(read("こんにちは"), ["コンニチワ"]);
        assert_eq!(read("音楽 music"), ["オンガク", "music"]);
    }
}
