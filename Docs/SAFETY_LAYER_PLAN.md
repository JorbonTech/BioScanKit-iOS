# BioScanKit Safety Layer 方案（识别矩阵「安全/真伪」升级）

> 目标：把现有「识别 App 矩阵」从"这是什么"升级为"安不安全 / 能不能吃 / 是不是真的"。
> 一份跨 App 复用的共享能力，落地为 BioScanKit 的一个新模块 `BioScanSafety`（iOS pod + Android module）。

---

## 1. 背景：识别 App 的真正价值是「安全 / 真伪判断」

来自 Reddit 25+ 社区、约 2 万条评论的需求挖掘，反复印证同一个规律——用户最焦虑的不是"它叫什么"，而是"危不危险"：

- 蘑菇：致命鹅膏（Amanita）误食、毒芹 vs 野胡萝卜之争
- 蛇：社区已用 `!venomous` / `!harmless` 标准化标注
- 植物：对猫/狗有毒（百合、绿萝、万年青）
- 宝石（r/whatsthisrock）：`看到气泡了吗？那是玻璃/树脂`（423 赞）——**真假鉴别**
- 鱼（r/whatsthisfish）：`ciguatera 雪卡毒素，致命`——**能不能吃**
- 蜂蜜：`中国稀释蜂蜜/糖水冒充`（283 赞）——**真伪**

而通用识别工具（Google Lens / iNaturalist / PictureThis）**只给名字，不给安全/真伪判断**。这就是差异化空白。

---

## 2. 现状：你的识别矩阵 + BioScanKit

**识别 App 矩阵**
- iNature / PlantCam（植物·物种）
- MrMushroom（蘑菇）、MrRock / Dr. Rock（岩石·矿物）
- MrFish / Dr. Fish（鱼）、MrBird / NatureEar / Dr.Bird（鸟·声音）
- PetCat（宠物）、Doctor（健康）

**BioScanKit 现有模块**（iOS pods / Android modules 一一对应）
- `analytics`、`capture`、`cloudsync`(+drive)、`design`、`paywall`、`settings`

**缺口**：没有统一的「安全判断」层。每个 App 各做各的，安全数据（毒性/可食/真伪）无法共享。

**已有基础**：iNature 的 `species` 表已有 `edible / poisonous / medicinal / toxicity_level / toxicity_note / pet_friendly` 字段和 UI；BioScanKit 有 `capture`（识别流程）和 `paywall`（变现）。

---

## 3. 方案：新增 `BioScanSafety` 模块

### 3.1 定位
识别结果之后的**后处理层（enrichment）**：输入"识别到的物种 + 置信度 + 地点"，输出"安全/真伪评估"。可被任意识别 App 接入。

### 3.2 数据模型（双端一致）

```swift
// iOS (Swift)
public enum SafetyVerdict { case safe, caution, danger, unknown }
public enum EdibleStatus { case edible, inedible, toxic, deadly, unknown }

public struct SafetyAssessment {
    public let verdict: SafetyVerdict          // 红/黄/绿
    public let edible: EdibleStatus
    public let petRisk: [PetKind: PetRisk]     // .dog/.cat/.horse -> safe/toxic/deadly
    public let confidence: Double              // 0...1，诚实置信度
    public let lookalikes: [DangerLookalike]   // 最像它的危险种
    public let action: String                  // "请勿食用 / 保持距离 / 洗手"
    public let disclaimer: String
}

public protocol SafetyAssessing {
    func assess(speciesId: Int64, confidence: Double, location: GeoPoint?, date: Date) -> SafetyAssessment
}
```

```kotlin
// Android (Kotlin)
enum class SafetyVerdict { SAFE, CAUTION, DANGER, UNKNOWN }
enum class EdibleStatus { EDIBLE, INEDIBLE, TOXIC, DEADLY, UNKNOWN }

data class SafetyAssessment(
    val verdict: SafetyVerdict,
    val edible: EdibleStatus,
    val petRisk: Map<PetKind, PetRisk>,
    val confidence: Double,
    val lookalikes: List<DangerLookalike>,
    val action: String,
    val disclaimer: String,
)

interface SafetyAssessing {
    fun assess(speciesId: Long, confidence: Double, location: GeoPoint?, date: Instant): SafetyAssessment
}
```

### 3.3 数据表（打包进离线包，随 App 分发）

```sql
CREATE TABLE species_safety (
  species_id      INTEGER PRIMARY KEY,
  edible          TEXT,        -- edible/inedible/toxic/deadly/unknown
  poisonous       INTEGER,     -- 0/1
  toxicity_level  TEXT,        -- low/medium/high
  toxicity_note   TEXT,        -- 具体症状/部位/急救（不要模板套话）
  safe_for_dog    INTEGER,     -- 0/1/NULL
  safe_for_cat    INTEGER,
  safe_for_horse  INTEGER,
  lookalike_ids   TEXT,        -- JSON 数组：最像它的危险种 species_id
  region          TEXT,        -- 分布/适用地区（ISO 或区域码）
  action_note     TEXT,        -- 行动建议
  source          TEXT         -- 数据来源（ASPCA/Index Fungorum/CDC/...），便于审计
);
```

### 3.4 接入点（挂在识别流程之后）
- iOS：`BioScanCapture` 的 `PhotoRecognitionFlow` 拿到结果后调用 `SafetyAssessing.assess(...)`，结果注入 `RecognitionModels`。
- Android：`capture` 模块识别回调里调用，`PredictionKnowledgeEnricher` 合并 `SafetyAssessment`（现有 `petFriendly / toxicityLevel` 逻辑可迁进来统一）。

### 3.5 UI 规范（统一）
- 顶部**红/黄/绿**安全横幅 + 置信度条
- 低置信度 → 强制"请勿食用/接触"（诚实优先）
- 显示"**最像它的危险种**"对照卡
- 拍摄引导（"再拍菌褶/菌柄底部/矿物解理面"）
- 固定免责：仅供参考、不替代专业判断
- **离线优先**（野外无信号是常态，也是你现有 App 的强项）

---

## 4. 每个 App 的标签规则

| App | 核心 Safety 维度 | 红/黄/绿判定 |
|-----|-----------------|-------------|
| **MrMushroom** | 可食性 / 毒性 / 致命易混种 | 可食=绿；毒性未知/需加工=黄；有毒/致命=红 |
| **MrFish** | 可食性 + 毒鱼（ciguatera）/ 保护物种 | 安全可食=绿；需处理/区域风险=黄；有毒/保护=红 |
| **MrRock** | 真假宝石 / 矿物（真货 vs 玻璃/树脂/矿渣/染色） | 天然=绿；疑似处理=黄；玻璃/树脂/合成=红 |
| **iNature / PlantCam** | 有毒植物 + 宠物安全 | 安全=绿；轻微毒=黄；剧毒/对宠物致命=红 |
| **NatureEar / MrBird** | （鸟少致命，优先级低，可后置） | — |

统一规则：**安全判断随置信度衰减**——低置信度时 verdict 强制降级为 caution/unknown，避免"假装很准"。

---

## 5. 数据源（权威、可审计）

- 蘑菇：Index Fungorum、CDC、各地毒物中心
- 植物/宠物：ASPCA Toxic & Non-Toxic Plants（cat/dog/horse）
- 鱼：FDA ciguatera 资料、各国渔业/保护名录
- 宝石/矿物：矿物学/宝石学数据库（真伪判据：气泡、折射率、硬度、解理）
- 文献依据：**你已有的 `pubmed-api`**（毒性/可食文献）
- 每条数据带 `source` 字段，便于专家复核与免责。

---

## 6. 商业化（贴合你现有模式）

- **免费**：识别 + 基础名称
- **Pro / 安全包**（订阅或一次性内购，二者都试）：
  - 安全评级 + 易混淆危险种对照
  - 离线高危物种库
  - 宠物安全模式（猫/狗/马）
  - 拍后急救卡 / 就近急诊导流
- 建议：沿用 BioScanKit 现有 `paywall` / `billing-revenuecat` 模块，做「安全识别 Pro」内购，先测订阅 acceptance。

---

## 7. 落地路线图（MVP）

1. **数据先行**：选 1 个垂直先做透——建议 **MrMushroom（毒性最强）** 或 **MrRock（竞争少、经济价值强）**。先覆盖 50-100 个关键物种/矿物。
2. **BioScanSafety 模块**：iOS pod + Android module，一个 `SafetyAssessing` 实现 + 离线 sqlite。
3. **单 App 接入验证**：结果页安全横幅 + 置信度 + 免责；埋点看 Pro 转化。
4. **复制**：同一 SafetyKit 接入第二个 App（不同 verdict 规则），验证复用性。
5. **订阅实验**：A/B 一次性买断 vs 订阅。

---

## 8. 风险

- **法律责任**：误判可能致中毒/损失 → 强免责、保守默认（不确定=危险）、导流专业机构，不做诊断。
- **准确性天花板**：近缘种/相似矿物图片难分 → 用"诚实置信度 + 易混种对照"把不确定性产品化。
- **区域差异**：物种/法规全球不同 → `region` 字段 + 分区建库，先做 1-2 个高频地区。
- **数据版权**：ASPCA 等需遵守条款，自建摘要而非直接复制。
- **伦理**：不做"教你吃野蘑菇"的鼓励性内容，定位为"安全防护"。

---

## 9. 一句话

**不要再做新的识别 App；给现有矩阵统一装一个「安不安全 / 真不真」的大脑（BioScanKit Safety 层）**——复用识别引擎、避开红海、踩中付费刚需，是和你技术栈、产品矩阵、市场空白都最契合的方向。
