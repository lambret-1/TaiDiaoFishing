# 01 · 著作与系统思考

## 书与课程地图

| 作品 | 主题 | 结构特征 |
|---|---|---|
| Hacking with Swift | iOS 入门到 39 个项目 | 全项目驱动，附 300 条知识库 |
| Pro Swift | Swift 进阶 | 语言特性与写法 |
| Swift Design Patterns | 设计模式 | 模式 + Swift 实现 |
| Server-Side Swift | 服务端 | Vapor 等 |
| Hacking with macOS/watchOS/tvOS | 多平台 | 项目制 |
| Swift Coding Challenges | 练习 | 面试/算法题 |
| 100 Days of SwiftUI | 系统入门 | 100 天、20 个 App、测试与证书 |
| Dive Into SpriteKit | 2D 游戏 | 4 个项目、200+ 组合、短课 |
| Pro SwiftUI | SwiftUI 进阶 | 布局、身份、性能、动画 |
| Swift Concurrency by Example | 并发 | 问题—做法—例子 |
| SwiftData by Example | 持久化 | 新框架 + 尖刺提示 |
| Everything but the Code | 发布与经营 | 验证、定价、营销、迭代 |

## 系统思考一：学习是项目驱动的

- 概念不单独教，放在项目里出现。
- 每个项目有可见终点，学员能立刻应用。
- 项目之间难度递进：WeSplit → Guess the Flag → Moonshot → Flashzilla → SnowSeeker。
- 课程结束不是「学完」，是「有 20 个能改的作品」。

## 系统思考二：选型看平台覆盖率

- SwiftUI 三限制：API 覆盖、采用率、社区支持。
- SwiftData：只支持 iOS 17+，Core Data 有 20 年成熟度。
- Swift Concurrency：语言特性可 back deploy，新 API 不行。
- 结论不是「不用新东西」，是「新东西 + 兜底路径」。

## 系统思考三：架构从痛点长出来

- Massive View Controller 的三刀：view code、delegate/data source、coordinator。
- 先跑起来，再重构；重构要可测试、可扩展、可维护。
- 不为了架构而架构。

## 系统思考四：布局是协商

- 父提议、子决定、父摆放。
- modifier 是包新视图。
- frame 不能强迫 Text 超出自然尺寸；fixedSize 才把理想尺寸提升为最小/最大。

## 系统思考五：发布是产品的一部分

- 验证点想 → 定价 → App Store 页面 → press kit → 发布节奏 → 迭代。
- 代码之外还有一半工作。
- 教育者自己下场做 App，才有资格讲这段。

## 和先验不一样的地方

- **推翻**：不是「只会入门」，进阶题材覆盖并发、SwiftData、SwiftUI 布局。
- **加深**：他的「项目驱动」有明确结构，不是随便做几个 demo。
- **新增**：「发布」是他近年的核心命题，之前完全没预期到。

## 来源

- https://books.apple.com/us/book/hacking-with-swift/id1081471667
- https://www.udemy.com/course/dive-into-spritekit/
- http://www.shturl.cc/8d15a821545591ff72bb09d99cb7183f
- http://www.shturl.cc/405c4e9b221c61e357de9a40e40a9fce
- http://www.shturl.cc/c3a6a63a3ad893a8fc6aab815f637837
- http://www.shturl.cc/080997ef56565f06dcf190a833ba52d9
- https://social.shadowfacts.net/users/APGLdKDusXriWbornE
