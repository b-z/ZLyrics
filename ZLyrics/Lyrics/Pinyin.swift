// ZLyrics · MPL-2.0

import Foundation

/// Hanyu Pinyin with tone marks for Mandarin lyrics, one syllable per character (ICU Han-Latin).
enum Pinyin {
    /// Each Han character with its syllable; other text in plain runs (as Jyutping.segments).
    static func segments(_ text: String) -> [(text: String, ruby: String?)] {
        var result: [(String, String?)] = []
        var plain = ""
        var run = ""
        func flushRun() {
            guard !run.isEmpty else { return }
            if !plain.isEmpty { result.append((plain, nil)); plain = "" }
            for (c, r) in zip(run, syllables(run)) { result.append((String(c), r)) }
            run = ""
        }
        for c in text {
            if Jyutping.isHan(c) { run.append(c) } else { flushRun(); plain.append(c) }
        }
        flushRun()
        if !plain.isEmpty { result.append((plain, nil)) }
        return result
    }

    /// Syllables for a run of Han characters. ICU reads one character at a time, so common words
    /// whose characters read otherwise (银行 háng, 音乐 yuè, 睡觉 jiào) come from `words`, longest
    /// match first; a few characters get the reading lyrics use most; 地 after a doubled
    /// character (慢慢地) is the particle de, as is 地 on its own; nouns with 地 (大地 dì) are in `words`.
    static func syllables(_ run: String) -> [String] {
        let chars = Array(run)
        var out: [String] = []
        var i = 0
        while i < chars.count {
            var matched = false
            for len in stride(from: min(maxWord, chars.count - i), through: 2, by: -1) {
                if let py = words[String(chars[i..<(i + len)])] {
                    out += py; i += len; matched = true; break
                }
            }
            if matched { continue }
            let c = chars[i]
            if c == "地", i >= 2, chars[i - 1] == chars[i - 2] { out.append("de") }
            else if let d = defaults[c] { out.append(d) }
            else { out.append(String(c).applyingTransform(.mandarinToLatin, reverse: false) ?? "") }
            i += 1
        }
        return out
    }

    /// Readings lyrics use more often than ICU's choice.
    private static let defaults: [Character: String] = ["得": "de", "长": "cháng", "長": "cháng", "尽": "jìn", "盡": "jìn", "脏": "zāng", "髒": "zāng"]

    private static let maxWord = 6

    /// Word → syllables, in Simplified and Traditional characters.
    private static let words: [String: [String]] = {
        var d: [String: [String]] = [:]
        for line in wordList.split(separator: "\n") {
            let parts = line.split(separator: " ").map(String.init)
            guard parts.count > 1 else { continue }
            let syl = Array(parts.dropFirst())
            d[parts[0]] = syl
            if let hant = parts[0].applyingTransform(StringTransform("Hans-Hant"), reverse: false), hant.count == parts[0].count, d[hant] == nil {
                d[hant] = syl
            }
        }
        return d
    }()

    private static let wordList = """
    银行 yín háng
    行业 háng yè
    行行 háng háng
    排行 pái háng
    内行 nèi háng
    外行 wài háng
    行列 háng liè
    音乐 yīn yuè
    乐队 yuè duì
    乐器 yuè qì
    乐曲 yuè qǔ
    乐章 yuè zhāng
    乐团 yuè tuán
    声乐 shēng yuè
    乐谱 yuè pǔ
    弦乐 xián yuè
    摇滚乐 yáo gǔn yuè
    睡觉 shuì jiào
    午觉 wǔ jiào
    一觉 yí jiào
    重新 chóng xīn
    重来 chóng lái
    重复 chóng fù
    重逢 chóng féng
    重温 chóng wēn
    重叠 chóng dié
    重生 chóng shēng
    重演 chóng yǎn
    重回 chóng huí
    重现 chóng xiàn
    重拾 chóng shí
    重启 chóng qǐ
    重写 chóng xiě
    重聚 chóng jù
    重遇 chóng yù
    万重 wàn chóng
    重重 chóng chóng
    重燃 chóng rán
    重返 chóng fǎn
    重头 chóng tóu
    还给 huán gěi
    归还 guī huán
    还钱 huán qián
    偿还 cháng huán
    还原 huán yuán
    还清 huán qīng
    奉还 fèng huán
    首都 shǒu dū
    都市 dū shì
    成都 chéng dū
    京都 jīng dū
    古都 gǔ dū
    都城 dū chéng
    成为 chéng wéi
    以为 yǐ wéi
    作为 zuò wéi
    认为 rèn wéi
    行为 xíng wéi
    为难 wéi nán
    无能为力 wú néng wéi lì
    化为 huà wéi
    视为 shì wéi
    称为 chēng wéi
    变为 biàn wéi
    为止 wéi zhǐ
    难为 nán wéi
    为人 wéi rén
    所作所为 suǒ zuò suǒ wéi
    自以为 zì yǐ wéi
    相处 xiāng chǔ
    处理 chǔ lǐ
    处境 chǔ jìng
    独处 dú chǔ
    处置 chǔ zhì
    空白 kòng bái
    有空 yǒu kòng
    空隙 kòng xì
    空闲 kòng xián
    空位 kòng wèi
    空档 kòng dàng
    爱好 ài hào
    好奇 hào qí
    好客 hào kè
    好胜 hào shèng
    喜好 xǐ hào
    头发 tóu fa
    白发 bái fà
    长发 cháng fà
    短发 duǎn fà
    发丝 fà sī
    黑发 hēi fà
    秀发 xiù fà
    发梢 fà shāo
    白头发 bái tóu fa
    一只 yì zhī
    两只 liǎng zhī
    只身 zhī shēn
    船只 chuán zhī
    形单影只 xíng dān yǐng zhī
    数星星 shǔ xīng xing
    数不清 shǔ bu qīng
    数不尽 shǔ bu jìn
    数着 shǔ zhe
    细数 xì shǔ
    倒数 dào shǔ
    数一数 shǔ yi shǔ
    照相 zhào xiàng
    真相 zhēn xiàng
    相机 xiàng jī
    长相 zhǎng xiàng
    相片 xiàng piàn
    首相 shǒu xiàng
    朝阳 zhāo yáng
    朝夕 zhāo xī
    今朝 jīn zhāo
    朝朝暮暮 zhāo zhāo mù mù
    一朝 yì zhāo
    朝露 zhāo lù
    朝气 zhāo qì
    少年 shào nián
    少女 shào nǚ
    年少 nián shào
    少爷 shào ye
    青少年 qīng shào nián
    便宜 pián yi
    角色 jué sè
    主角 zhǔ jué
    配角 pèi jué
    尽管 jǐn guǎn
    尽量 jǐn liàng
    尽早 jǐn zǎo
    尽快 jǐn kuài
    答应 dā ying
    回应 huí yìng
    反应 fǎn yìng
    适应 shì yìng
    响应 xiǎng yìng
    感应 gǎn yìng
    对应 duì yìng
    应对 yìng duì
    当作 dàng zuò
    当做 dàng zuò
    当成 dàng chéng
    上当 shàng dàng
    当真 dàng zhēn
    恰当 qià dàng
    妥当 tuǒ dàng
    旋转 xuán zhuàn
    转动 zhuàn dòng
    打转 dǎ zhuàn
    转圈 zhuàn quān
    团团转 tuán tuán zhuàn
    歌曲 gē qǔ
    曲子 qǔ zi
    一曲 yì qǔ
    曲调 qǔ diào
    作曲 zuò qǔ
    舞曲 wǔ qǔ
    序曲 xù qǔ
    曲终 qǔ zhōng
    小曲 xiǎo qǔ
    戏曲 xì qǔ
    调皮 tiáo pí
    调整 tiáo zhěng
    调和 tiáo hé
    协调 xié tiáo
    空调 kōng tiáo
    给予 jǐ yǔ
    供给 gōng jǐ
    宝藏 bǎo zàng
    西藏 xī zàng
    灾难 zāi nàn
    苦难 kǔ nàn
    患难 huàn nàn
    难民 nàn mín
    磨难 mó nàn
    遇难 yù nàn
    模样 mú yàng
    一模一样 yì mú yí yàng
    漂流 piāo liú
    漂泊 piāo bó
    漂浮 piāo fú
    漂荡 piāo dàng
    漂亮 piào liang
    兴奋 xīng fèn
    复兴 fù xīng
    兴起 xīng qǐ
    兴旺 xīng wàng
    缘分 yuán fèn
    部分 bù fen
    过分 guò fèn
    身分 shēn fèn
    本分 běn fèn
    成分 chéng fèn
    福分 fú fèn
    情分 qíng fèn
    天分 tiān fèn
    出差 chū chāi
    差别 chā bié
    差异 chā yì
    落差 luò chā
    时差 shí chā
    偏差 piān chā
    参差 cēn cī
    差不多 chà bu duō
    薄弱 bó ruò
    单薄 dān bó
    稀薄 xī bó
    淡薄 dàn bó
    刻薄 kè bó
    薄情 bó qíng
    轻薄 qīng bó
    弹琴 tán qín
    弹吉他 tán jí tā
    弹奏 tán zòu
    弹唱 tán chàng
    弹指 tán zhǐ
    背包 bēi bāo
    背负 bēi fù
    背起 bēi qǐ
    散步 sàn bù
    松散 sōng sǎn
    散文 sǎn wén
    懒散 lǎn sǎn
    自传 zì zhuàn
    传记 zhuàn jì
    种花 zhòng huā
    种下 zhòng xià
    播种 bō zhǒng
    种树 zhòng shù
    种植 zhòng zhí
    耕种 gēng zhòng
    露出 lòu chū
    露面 lòu miàn
    露脸 lòu liǎn
    倒下 dǎo xià
    摔倒 shuāi dǎo
    跌倒 diē dǎo
    打倒 dǎ dǎo
    倒塌 dǎo tā
    晕倒 yūn dǎo
    推倒 tuī dǎo
    醉倒 zuì dǎo
    绊倒 bàn dǎo
    倾倒 qīng dǎo
    恶心 ě xin
    厌恶 yàn wù
    可恶 kě wù
    几乎 jī hū
    茶几 chá jī
    干净 gān jìng
    干杯 gān bēi
    干燥 gān zào
    干涸 gān hé
    干脆 gān cuì
    饼干 bǐng gān
    干枯 gān kū
    晒干 shài gān
    擦干 cā gān
    流干 liú gān
    哭干 kū gān
    风干 fēng gān
    反省 fǎn xǐng
    肮脏 āng zāng
    心脏 xīn zàng
    教书 jiāo shū
    教我 jiāo wǒ
    教你 jiāo nǐ
    睡着 shuì zháo
    着急 zháo jí
    着迷 zháo mí
    着火 zháo huǒ
    着凉 zháo liáng
    着陆 zhuó lù
    着想 zhuó xiǎng
    执着 zhí zhuó
    了解 liǎo jiě
    了不起 liǎo bu qǐ
    了却 liǎo què
    了结 liǎo jié
    明了 míng liǎo
    一了百了 yì liǎo bǎi liǎo
    不了 bu liǎo
    不了了之 bù liǎo liǎo zhī
    得到 dé dào
    获得 huò dé
    取得 qǔ dé
    难得 nán dé
    不得不 bù dé bù
    得意 dé yì
    得失 dé shī
    心得 xīn dé
    得救 dé jiù
    赢得 yíng dé
    得以 dé yǐ
    得不到 dé bu dào
    求之不得 qiú zhī bù dé
    不得 bù dé
    舍不得 shě bu de
    值得 zhí de
    舍得 shě de
    记得 jì de
    觉得 jué de
    晓得 xiǎo de
    懂得 dǒng de
    显得 xiǎn de
    变得 biàn de
    免得 miǎn de
    长大 zhǎng dà
    成长 chéng zhǎng
    生长 shēng zhǎng
    长辈 zhǎng bèi
    校长 xiào zhǎng
    家长 jiā zhǎng
    队长 duì zhǎng
    船长 chuán zhǎng
    增长 zēng zhǎng
    滋长 zī zhǎng
    长出 zhǎng chū
    长老 zhǎng lǎo
    长成 zhǎng chéng
    班长 bān zhǎng
    市长 shì zhǎng
    目的 mù dì
    的确 dí què
    的士 dí shì
    暖和 nuǎn huo
    附和 fù hè
    唱和 chàng hè
    不停地 bù tíng de
    拼命地 pīn mìng de
    用力地 yòng lì de
    疯狂地 fēng kuáng de
    不断地 bú duàn de
    努力地 nǔ lì de
    大声地 dà shēng de
    安静地 ān jìng de
    温柔地 wēn róu de
    勇敢地 yǒng gǎn de
    自由地 zì yóu de
    认真地 rèn zhēn de
    孤单地 gū dān de
    简单地 jiǎn dān de
    快乐地 kuài lè de
    默默地 mò mò de
    轻轻地 qīng qīng de
    静静地 jìng jìng de
    慢慢地 màn màn de
    悄悄地 qiāo qiāo de
    深深地 shēn shēn de
    紧紧地 jǐn jǐn de
    偷偷地 tōu tōu de
    渐渐地 jiàn jiàn de
    狠狠地 hěn hěn de
    傻傻地 shǎ shǎ de
    一点一点地 yì diǎn yì diǎn de
    一步一步地 yí bù yí bù de
    独自地 dú zì de
    默然地 mò rán de
    朋友 péng you
    我们 wǒ men
    你们 nǐ men
    他们 tā men
    她们 tā men
    东西 dōng xi
    时候 shí hou
    什么 shén me
    怎么 zěn me
    这么 zhè me
    那么 nà me
    多么 duō me
    为什么 wèi shén me
    喜欢 xǐ huan
    告诉 gào su
    明白 míng bai
    清楚 qīng chu
    已经 yǐ jīng
    眼睛 yǎn jing
    衣服 yī fu
    名字 míng zi
    地方 dì fang
    事情 shì qing
    休息 xiū xi
    消息 xiāo xi
    心思 xīn si
    日子 rì zi
    样子 yàng zi
    孩子 hái zi
    妈妈 mā ma
    爸爸 bà ba
    哥哥 gē ge
    姐姐 jiě jie
    宝贝 bǎo bèi
    大地 dà dì
    天地 tiān dì
    地球 dì qiú
    土地 tǔ dì
    满地 mǎn dì
    遍地 biàn dì
    一地 yí dì
    落地 luò dì
    原地 yuán dì
    此地 cǐ dì
    地上 dì shàng
    地下 dì xià
    地图 dì tú
    地狱 dì yù
    地平线 dì píng xiàn
    心地 xīn dì
    地址 dì zhǐ
    天涯海角 tiān yá hǎi jiǎo
    地铁 dì tiě
    地面 dì miàn
    地点 dì diǎn
    地位 dì wèi
    地带 dì dài
    地老天荒 dì lǎo tiān huāng
    天长地久 tiān cháng dì jiǔ
    田地 tián dì
    草地 cǎo dì
    雪地 xuě dì
    陆地 lù dì
    本地 běn dì
    当地 dāng dì
    各地 gè dì
    异地 yì dì
    基地 jī dì
    阵地 zhèn dì
    境地 jìng dì
    余地 yú dì
    墓地 mù dì
    圣地 shèng dì
    地震 dì zhèn
    就地 jiù dì
    在地 zài dì
    倒地 dǎo dì
    跪地 guì dì
    天和地 tiān hé dì
    """
}
