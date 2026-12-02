# Paul Hudson · 案例库

深度档 20 张。每张卡按「处境—动作—他的说法—后来—可类比—出处」写。
「一手」= 他的书、课、演讲、帖子；「二手」= 社区、媒体、学员记录。

## C01 · 2016 · 用 39 个项目教完 iOS

- **处境**：Swift 刚换了几次语法，市面上的书多按语言特性排章节，新手学完还是不会做 App。
- **他做了什么**：写《Hacking with Swift》，从零基础带到 39 个完成项目，覆盖 UIKit、SpriteKit、WebKit、Core Graphics、Core Data、Core Image、Core Location、MapKit；附近 300 条 Swift Knowledge Base 片段。
- **他的说法**："Everything is taught as part of a practical project, so you can immediately apply your knowledge as you learn." —— Apple Books 出版说明，2016
- **后来**：这本书成了 Hacking with Swift 的入口，后续所有书都沿用「by Example / 项目驱动」的结构。
- **可以类比到**：怎么给完全新手设计第一条学习路径。
- **出处**：https://books.apple.com/us/book/hacking-with-swift/id1081471667 · 可信度：一手（出版说明）

## C02 · 2017 · 让学员自己决定游戏长什么样

- **处境**：2D 游戏课很多，但大多是「照着敲一遍」，学员做完一个就不会做第二个。
- **他做了什么**：做《Dive Into SpriteKit》，4 个完整游戏、200+ 种组合；在关键节点给选项——玩家形象、触摸还是重力感应、奖励还是惩罚、要不要智能炸弹；每节课尽量短，配一个包含所有分支的 companion app。
- **他的说法**："Although this course is designed to teach you SpriteKit, it is explicitly not designed to teach you Swift." —— Udemy 课程页
- **后来**：课程被当成 SpriteKit 的「可查阅文档」用，学员可以按任意顺序做项目。
- **可以类比到**：怎么教一门手艺，而不把学员教成复读机。
- **出处**：https://www.udemy.com/course/dive-into-spritekit/ · 可信度：一手（课程页）

## C03 · 2017 · 在播客里谈「教学、Storyboard 与代码」

- **处境**：Swift by Sundell 第 9 期，主持人 John Sundell 请他聊学习与教学、Storyboards vs XIBs vs code、游戏开发、Server-Side Swift。
- **他做了什么**：没有站队「代码写 UI 一定更好」，而是把几种方式的适用场景摊开讲；同时谈自己怎么做教学、怎么用间隔重复（节目里链接了 spaced repetition 与 Duolingo）。
- **他的说法**：节目标题叫 "The answer is YES"，本身就是他的态度——很多二选一的问题，答案是「都要」。—— Swift by Sundell，2017
- **后来**：这种「不站队、讲条件」的方式，成了他后来回答 SwiftUI vs UIKit 的模板。
- **可以类比到**：被人逼着选边时，怎么把问题还原成条件。
- **出处**：https://swiftbysundell.com/podcast/9/ · 可信度：一手（本人受访）

## C04 · 2018 · 台上现场拆一个烂 App

- **处境**：Swift Heroes 都灵场，题目是「Separation of concerns: Refactoring view controllers live」。Massive View Controller 是 iOS 圈的老问题，但多数人不知道怎么下手。
- **他做了什么**：拿一个结构问题很多的示例 App，当场重构：把 view 代码挪到合理位置；把 delegate / data source 拆成新类；用 coordinator 简化导航。全程 live coding。
- **他的说法**："The end result will be a smarter, simpler architecture that is more testable, more scalable, and most importantly more maintainable." —— Swift Heroes 演讲摘要，2018
- **后来**：这场演讲成了他「先跑起来、再拆架构」的公开样本。
- **可以类比到**：代码烂到不敢动时，从哪三刀切。
- **出处**：https://swiftheroes.com/2018/paul-hudson/ · 可信度：一手（演讲摘要）

## C05 · 2020 · 讲「升级技能」，不讲「学新语法」

- **处境**：Swift 每年更新，开发者追新 API 追得很累，核心能力却没长。
- **他做了什么**：在 Empower Apps 做《Upgrading Your Skills in 2020》，把「核心技能」和「编码技能」分开：核心技能包括沟通、内部演讲、即兴表达；Swift 侧讲 SwiftUI 的新模式、单元测试、Git、Shell、正则；还提「Swift 开发的享乐跑步机」和「什么时候升级旧项目？答案是昨天」。
- **他的说法**：节目大纲里直接写 "Why it's important to have Core Skills and not just Coding Skills?" —— Empower Apps，2020
- **后来**：这套「核心技能优先」的观点，和他后来写《Everything but the Code》是一条线。
- **可以类比到**：技术更新太快时，先补什么才不会白学。
- **出处**：https://future.forem.com/empowerappsshow/upgrading-your-skills-in-2020-with-paul-hudson · 可信度：一手（演讲大纲）

## C06 · 2019–2025 · 100 天，20 个 App

- **处境**：免费入门内容很多，但大多碎片化，学完没有完整作品。
- **他做了什么**：设计 100 Days of SwiftUI：100 天结构化课程，从语言基础到 SwiftData、CoreML、MapKit、Core Image、Core Haptics、iPad 布局，再到 SwiftUI/UIKit 互操作；做出 20 个完整 App；第 100 天有 100 题测试与证书。
- **他的说法**：学员记录里写课程「frequent moments of invaluable practice and rock-solid theory」，并列出 WeSplit、Guess the Flag、Moonshot、Habit、Bookworm、Flashzilla 等 20 个 App —— 学员 README，2025
- **后来**：它成了很多人进入 iOS 的第一条完整路径，也被批评「做完 20 个 App 仍不会上架」。
- **可以类比到**：怎么把「入门」做成一条有终点的路，而不是一堆链接。
- **出处**：https://gitlab.com/antoniopombeiro/100-days-of-swiftui/-/blob/main/README.md · 可信度：二手（学员记录）

## C07 · 2021 前后 · 「SwiftUI 是未来，但 UIKit 不能丢」

- **处境**：SwiftUI 火了之后，新手最常问：「我该学 SwiftUI 还是 UIKit？」
- **他做了什么**：没有顺着情绪答「忘了 UIKit」，而是列出三个限制——API 覆盖有限、采用率有限、社区支持有限；结论是 SwiftUI 100% 是未来，但未来一两年要上架，UIKit 100% 得会。
- **他的说法**："The answer folks seem to want to hear is 'forget that old UIKit thing - you should focus on SwiftUI!' However, the simple truth is that the vast majority of people won't find success with that advice." —— SwiftUI by Example
- **后来**：这段回答被反复引用，成了「SwiftUI vs UIKit」最常被转的理性版本。
- **可以类比到**：新技术被吹爆时，怎么给新手一个不后悔的答案。
- **出处**：http://www.shturl.cc/8d15a821545591ff72bb09d99cb7183f · 可信度：一手（书内章节）

## C08 · 2020s · 用「父子协商」解释布局

- **处境**：SwiftUI 新手最常见的困惑：为什么 frame 设了 300，Text 还是不听话？为什么图片被压扁？
- **他做了什么**：把 SwiftUI 布局拆成三步：父视图提议尺寸、子视图选择尺寸、父视图摆放；再指出 modifier 大多数是在原视图外面包一层新视图，所以「改的是新视图，不是原视图」。
- **他的说法**："A parent view proposes a size for its child. Based on that information, the child then chooses its own size and the parent view must respect that choice. The parent view then positions the child in its coordinate space." —— Pro SwiftUI 样章
- **后来**：这套解释被他用来讲 frame、fixedSize、resizable 的行为差异。
- **可以类比到**：UI 不对时，怎么从「谁提议、谁决定、谁摆放」三步定位。
- **出处**：http://www.shturl.cc/405c4e9b221c61e357de9a40e40a9fce · 可信度：一手（书内样章）

## C09 · 2023 前后 · 承认 SwiftData「全是尖刺」

- **处境**：SwiftData 刚出，Apple 把它包装成 Core Data 的现代替代；但只支持 iOS 17+，文档少，边界多。
- **他做了什么**：写《SwiftData by Example》，没有只写「多简单」，而是把坑标出来：SwiftData 很新，Core Data 二十年成熟度不是白来的；很多 Core Data 功能没暴露；会经常撞到边缘情况。
- **他的说法**："SwiftData has more sharp edges than a porcupine's dance party." —— SwiftData by Example 样章
- **后来**：他给读者的建议是：先把 SwiftData 当新工具，别把主项目当试验田；Important / Tip 标出来的地方都是他踩过的。
- **可以类比到**：新框架被官方吹得很美时，怎么跟团队讲风险。
- **出处**：http://www.shturl.cc/c3a6a63a3ad893a8fc6aab815f637837 · 可信度：一手（书内样章）

## C10 · 2023 前后 · 第一章就说「这东西很难」

- **处境**：并发是 Swift 里最容易让人自我怀疑的主题，很多教程一上来就讲 actor、async/await，学员直接放弃。
- **他做了什么**：《Swift Concurrency by Example》第一章标题就是 "This stuff is hard"；先告诉读者「每个人都觉得难，你觉得难说明你脑子正常」，再承诺「尽量直接、可应用」，并劝纯新手晚点再来。
- **他的说法**："If you ever feel like you're struggling, it's okay - it's not you being stupid, it's just plain difficult stuff." —— Swift Concurrency by Example 样章
- **后来**：这本书的结构是「问题—做法—例子」，不是「概念—定义—练习」。
- **可以类比到**：教一个天然反直觉的主题，怎么先处理情绪再处理知识。
- **出处**：http://www.shturl.cc/080997ef56565f06dcf190a833ba52d9 · 可信度：一手（书内样章）

## C11 · 2025 · 社区说他「几乎一个人扛下了 Swift 的传播」

- **处境**：Hacker News 讨论 Swift 的现状，有人提到 Paul Hudson。
- **他做了什么**：没有参与争论；他的产出本身是证据——书、课程、文章、App 持续更新。
- **社区说法**："Paul Hudson has almost single-handedly taken over communicating the essentials of Swift to the world; he's fantastically reliable, brief but enthusiastic, guiding people around the many pitfalls." —— Hacker News，2025-05
- **后来**：这条评价被反复引用，成了他公共形象的一部分。
- **可以类比到**：一个人持续做同一件事十年，会变成基础设施。
- **出处**：http://www.shturl.cc/8555538cdf00949077e3dac209bd9e47 · 可信度：二手（社区评论）

## C12 · 2025 · 「广而浅」的批评

- **处境**：同一条 Hacker News 讨论里，有人肯定他，也有人批评 Swift 社区内容整体太浅。
- **他做了什么**：没有公开反驳；继续写 Pro 系列、并发、SwiftData 这些更硬的题材。
- **批评原话**："A lot of the community content is incredibly shallow. Most of them are fine with 'there's this feature and you can do X with it, cool right?' style-content, meaning very few people actually take the time to explain what the trade-offs are / performance considerations / how things work under the hood." —— Hacker News，2025-05
- **后来**：这条批评没有毁掉他的口碑，但成了评估他内容边界时必须写进去的一条。
- **可以类比到**：高产出的创作者，怎么面对「深度不够」的质疑。
- **出处**：http://www.shturl.cc/8555538cdf00949077e3dac209bd9e47 · 可信度：二手（社区批评）

## C13 · 2025 · 在印度讲「App Store 里怎么被看见」

- **处境**：Swift Bharat 大会，台下多是刚入行的 iOS 开发者，大家关心怎么写代码，不太关心怎么被看见。
- **他做了什么**：讲 App Store Connect 上的展示、营销与产品页，而不是讲 Swift 语法。
- **现场说法**："Paul Hudson talking about how your app shines in app store connect, marketing stuff about app on app store connect." —— 参会者博客，2025-09
- **后来**：这场演讲的内容，和他 2026 年的《Everything but the Code》是同一条线。
- **可以类比到**：技术大会该不该讲「非技术」的生存技能。
- **出处**：https://ashishkakkad.com/2025/09/swift-bharat-the-conference-like-never-before-in-india/ · 可信度：二手（参会记录）

## C14 · 2026 · 写一本不讲代码的 App 书

- **处境**：他会写代码，也会教代码；但大量独立开发者卡在「做完了，不知道怎么卖」。
- **他做了什么**：写《Everything but the Code》，覆盖从验证点想到卖出去的全过程，唯一不写的就是怎么构建 App；还请了 MacStories 等一线从业者贡献营销章节。
- **他的说法**："My new book Everything but the Code is packed with structured advice to help developers ship, and it's been hugely popular." —— Mastodon，2026
- **后来**：这本书成了他「发布是产品一部分」的公开主张。
- **可以类比到**：技术人该不该补商业与发布这一课。
- **出处**：https://social.shadowfacts.net/users/APGLdKDusXriWbornE · 可信度：一手（本人帖子）

## C15 · 2026 · 自己做一个 App：Hacktivate

- **处境**：教了这么多年，自己下场做产品是另一种可信度。
- **他做了什么**：上线 Hacktivate，用 240 个「capture the flag」挑战教真实网络安全技能，iPhone、iPad、Mac 一次买断。
- **他的说法**："It teaches real-world computer science skills through 240 'capture the flag' challenges, and works on iPhone, iPad, and Mac with one purchase." —— Mastodon，2026
- **后来**：他把它当成「教育者也能做产品」的样本，而不是只卖课。
- **可以类比到**：知识创作者要不要自己做一款产品验证方法。
- **出处**：https://social.shadowfacts.net/users/APGLdKDusXriWbornE · 可信度：一手（本人帖子）

## C16 · 2026 · 做 Kickstart，帮独立开发者上架

- **处境**：独立开发者最缺的不是代码，是上架、定价、页面、节奏这些琐事。
- **他做了什么**：做一个 macOS App「Kickstart」，目标是帮独立开发者在 App Store 成功。
- **他的说法**："Now I'm working on something bigger, and I'm calling it Kickstart – a macOS app to help indie developers succeed on the App Store." —— Mastodon，2026
- **后来**：项目在开发中，公开信息只有这条帖子和零星更新。
- **可以类比到**：把「发布难」做成工具，而不是只写一本书。
- **出处**：https://social.shadowfacts.net/users/APGLdKDusXriWbornE · 可信度：一手（本人帖子）

## C17 · 2026 · 在 Bloomberg 谈 Apple AI：等「好 API」

- **处境**：Apple 的 AI 能力被外界追着问，开发者既期待又怕又是一堆半成品。
- **他做了什么**：在 Bloomberg Tech 上谈开发者的期待，核心不是「Apple 快追上」，而是「给我们好用的 API」。
- **他的说法**：节目介绍写他 "hoping for some 'great APIs' from Apple" —— Bloomberg Tech 转述，2026
- **后来**：他没有预言具体功能，只把判断标准放在 API 质量上。
- **可以类比到**：平台新能力出现时，怎么判断它是不是真能用。
- **出处**：https://cybertechtv.com/developers-hope-for-big-leaps-from-apples-ai/ · 可信度：二手（节目转述）

## C18 · 2026 · 自己不懂的章节，去请教懂的人

- **处境**：写《Everything but the Code》时，营销、媒体关系不是他的强项。
- **他做了什么**：没有硬写，而是请 MacStories 的 John Voorhees 等人回答具体问题，把一线经验放进书里。
- **他的说法**：MacStories 写道，Paul 请他为「Prelaunch and Publicity」「Aftermath and Evolution」两章贡献见解 —— MacStories，2026
- **后来**：这本书的作者栏是他，但内容是多位从业者的经验拼起来的。
- **可以类比到**：写自己不熟的领域，是硬撑还是找专家。
- **出处**：https://www.macstories.net/linked/app-marketing-my-extended-qa-for-paul-hudsons-everything-but-the-code/ · 可信度：二手（合作方叙述）

## C19 · 2025 · 一个所有人都该停用的字符串 API

- **处境**：`replacingOccurrences(of:with:)` 用起来很顺手，但在某些字符串边界上会产生「随机到你想不到」的 bug。
- **他做了什么**：写文章说明应该改用 `replacing(_:with:)`，并在 Mastodon 上反复提醒。
- **他的说法**："TL;DR: You should use replacing(_:with:) rather than replacingOccurrences(of:with:)" —— 文章摘要，经 Mastodon 转发，2025
- **后来**：这条成了他「API 用错比架构错更常见」的代表案例。
- **可以类比到**：代码看着对、结果偶尔错，怎么从 API 语义找根因。
- **出处**：https://social.shadowfacts.net/users/APGLdKDusXriWbornE · 可信度：一手（本人转发）

## C20 · 2018 · 「喜欢 Swift，也喜欢咖啡」

- **处境**：Swift Heroes 给演讲者做简介，大多数人写头衔。
- **他做了什么**：列了一长串书名——Hacking with Swift、Pro Swift、Swift Design Patterns、Server-Side Swift、Hacking with macOS/watchOS/tvOS、Swift Coding Challenges——然后自嘲。
- **他的说法**："Suffice it to say, he quite likes Swift. And coffee. (But mostly Swift.) (And coffee.)" —— Swift Heroes 作者简介，2018
- **后来**：这句成了他的公共人设：高产、轻松、不端着。
- **可以类比到**：专业者怎么自我介绍，才不让人反感。
- **出处**：https://swiftheroes.com/2018/paul-hudson/ · 可信度：一手（本人提供的简介）
