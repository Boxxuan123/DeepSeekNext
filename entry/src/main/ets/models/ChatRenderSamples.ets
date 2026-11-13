import { ChatMessage, ChatSource } from './ChatMessage';

/** Local layout fixtures, never sent to a server or inserted into real history. */
export class ChatRenderSamples {
  static title(scenario: string): string {
    if (scenario === 'normal') {
      return '正态分布分布函数';
    }
    if (scenario === 'low-frequency' || scenario === 'search') {
      return '低频测试确认';
    }
    return '排版预览';
  }

  static messages(scenario: string = 'math'): ChatMessage[] {
    if (scenario === 'normal') {
      return ChatRenderSamples.normalMessages();
    }
    if (scenario === 'low-frequency') {
      return ChatRenderSamples.lowFrequencyMessages();
    }
    if (scenario === 'search') {
      return ChatRenderSamples.searchMessages();
    }
    const sources: ChatSource[] = [
      {
        id: 'citation:1', title: 'Normal distribution — cumulative distribution function',
        url: 'https://en.wikipedia.org/wiki/Normal_distribution',
        siteName: 'Wikipedia', date: '2025/11/20', snippet: '正态分布的累积分布函数、误差函数表示与概率密度函数。'
      },
      {
        id: 'citation:2', title: 'NIST — Normal Distribution',
        url: 'https://www.itl.nist.gov/div898/handbook/eda/section3/eda3661.htm',
        siteName: 'NIST', date: '2025/11/20', snippet: '正态分布的参数、密度函数与分布函数。'
      },
      {
        id: 'reference:1', title: 'MathJax — SVG Output',
        url: 'https://docs.mathjax.org/en/latest/output/svg.html',
        siteName: 'MathJax', date: '2026/08/03', snippet: '数学公式的 SVG 输出与独立图像。'
      }
    ];
    return [
      {
        id: 'preview-user-normal', role: 'user', content: '正态分布的分布函数是什么？请列出公式、对照表和计算代码，并说明参考来源。',
        reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
      },
      {
        id: 'preview-assistant-normal', role: 'assistant',
        reasoning: '先区分一般正态分布与标准正态分布，再说明累积概率和误差函数的关系。\n\n需要保留行内公式 $Z=(X-\\mu)/\\sigma$，并核对代码中的标准化步骤。',
        reasoningSeconds: 7, sources, searchQueries: ['normal distribution cumulative distribution function'],
        attachments: [], status: 'complete',
        content: '## 从密度得到累积概率\n\n若 $X\\sim N(\\mu,\\sigma^2)$，则分布函数 $F_X(x)=P(X\\leq x)$ 表示随机变量落在 $x$ 左侧的概率。[citation:1]\n\n$$\nF_X(x)=\\frac{1}{\\sigma\\sqrt{2\\pi}}\\int_{-\\infty}^{x}\\exp\\!\\left[-\\frac{(t-\\mu)^2}{2\\sigma^2}\\right]\\,\\mathrm{d}t\n$$\n\n### 标准正态分布\n\n令 $\\mu=0$、$\\sigma=1$，标准正态分布函数可以写成：\n\n\\[\n\\Phi(x)=\\frac12\\left[1+\\operatorname{erf}\\!\\left(\\frac{x}{\\sqrt2}\\right)\\right]\n\\]\n\n它满足 **单调递增**、$\\Phi(0)=\\frac12$ 以及对称关系 $\\Phi(-x)=1-\\Phi(x)$。[citation:2]\n\n| 变量 | 分布函数 | 说明 |\n| :--- | :---: | ---: |\n| 标准正态 $Z$ | $\\Phi(z)$ | 均值为 0 |\n| 一般正态 $X$ | $\\Phi((x-\\mu)/\\sigma)$ | 先做标准化 |\n\n> 累积概率与概率密度是不同的量。连续型变量在单个点的概率为 0。\n\n### 用 Python 计算\n\n```python\nfrom math import erf, sqrt\n\ndef normal_cdf(x, mu=0.0, sigma=1.0):\n    if sigma <= 0:\n        raise ValueError("sigma must be positive")\n    z = (x - mu) / sigma\n    return 0.5 * (1.0 + erf(z / sqrt(2.0)))\n\nprint(normal_cdf(1.96))  # approximately 0.975\n```\n\n- 将变量转换为标准正态变量。\n- 代入累积分布函数。\n  - 右尾概率为 $1-\\Phi(z)$。\n- [x] 保留公式、表格和代码的原始内容。\n- [ ] 根据具体参数计算结果。\n\n---\n\n### 矩阵与长公式\n\n协方差矩阵可以写成：\n\n$$\\Sigma=\\begin{pmatrix}\\sigma_1^2 & \\rho\\sigma_1\\sigma_2 \\\\ \\rho\\sigma_1\\sigma_2 & \\sigma_2^2\\end{pmatrix}$$\n\n较长的公式保留可读字号，左右滑动查看：\n\n$$\\mathbb{E}\\!\\left[\\left(\\sum_{i=1}^{n}a_iX_i\\right)^2\\right]=\\sum_{i=1}^{n}a_i^2\\mathbb{E}[X_i^2]+2\\sum_{1\\leq i<j\\leq n}a_ia_j\\mathbb{E}[X_iX_j]=\\boldsymbol{a}^{\\mathsf T}\\mathbb{E}[\\boldsymbol{X}\\boldsymbol{X}^{\\mathsf T}]\\boldsymbol{a}$$\n\n行内公式 $e^{i\\pi}+1=0$ 与普通文字应在同一段内排列。显示公式使用矢量图形。[reference:1]\n\n未知引用 [citation:99] 和普通的数组表达式 [3] 应保留原样。'
      },
      {
        id: 'preview-user-file', role: 'user', content: '再结合这份笔记，给出下一步的计算步骤。',
        reasoning: '', sources: [], searchQueries: [], status: 'complete',
        attachments: [{ id: 'preview-file', name: '概率与统计笔记.pdf', mimeType: 'application/pdf', size: 186204, status: 'ready' }]
      },
      {
        id: 'preview-assistant-interrupted', role: 'assistant',
        content: '1. 先整理已知参数 $\\mu$ 和 $\\sigma$。\n2. 然后计算标准化变量 $z=\\frac{x-\\mu}{\\sigma}$。\n3. 若计算尚未完成，保留当前内容，不将它标记为完整回答。',
        reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'interrupted',
        errorText: '回答已中断，已保留当前内容'
      }
    ];
  }

  private static normalMessages(): ChatMessage[] {
    return [{
      id: 'preview-normal-fourth-moment', role: 'assistant', reasoning: '', sources: [],
      searchQueries: [], attachments: [], status: 'complete',
      content: '也可以用分部积分直接算：\n\n' +
        '$$E(Z^4)=\\frac{1}{\\sqrt{2\\pi}}\\int_{-\\infty}^{\\infty}z^4e^{-z^2/2}\\,dz$$\n\n' +
        '令 $u=z^3$，$dv=ze^{-z^2/2}dz$，则 $du=3z^2dz$，$v=-e^{-z^2/2}$。边界项为 0，于是\n\n' +
        '$$E(Z^4)=\\frac{1}{\\sqrt{2\\pi}}\\int_{-\\infty}^{\\infty}3z^2e^{-z^2/2}\\,dz=3E(Z^2)=3$$\n\n' +
        '而 $E(Z^2)=1$（标准正态方差为 1）。\n\n' +
        '## 顺带：一般正态的四阶中心矩\n\n' +
        '若只关心中心矩，令 $Y=X-\\mu=\\sigma Z$，则\n\n' +
        '$$E[(X-\\mu)^4]=\\sigma^4E(Z^4)=3\\sigma^4$$\n\n' +
        '所以 $E(X^4)$ 中的 $\\mu^4+6\\mu^2\\sigma^2$ 部分，是把 $(\\mu+\\sigma Z)^4$ 展开后由均值偏移产生的交叉项。\n\n' +
        '总结：**公式本质是 $(\\mu+\\sigma Z)^4$ 展开后，利用标准正态的矩** $E(Z)=0$，$E(Z^2)=1$，$E(Z^3)=0$，$E(Z^4)=3$ **取期望得到的**。'
    }];
  }

  /** Covers both the collapsed and expanded reasoning reference screenshots. */
  private static lowFrequencyMessages(): ChatMessage[] {
    return [
      {
        id: 'preview-low-user-marker', role: 'user',
        content: '接口低频测试：请记住标记 HARMONY_WEB_1107，只回复 ACK-HARMONY_WEB_1107。',
        reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
      },
      {
        id: 'preview-low-assistant-marker', role: 'assistant', content: 'ACK-HARMONY_WEB_1107',
        reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
      },
      {
        id: 'preview-low-user-lowercase', role: 'user', content: '把刚才那句英文回复改成小写，只回复结果。',
        reasoning: '', sources: [], searchQueries: [], attachments: [], status: 'complete'
      },
      {
        id: 'preview-low-assistant-lowercase', role: 'assistant', content: 'ack-harmony_web_1107',
        reasoning: '用户要求把刚才的英文回复改成小写，只回复结果。将 ACK-HARMONY_WEB_1107 转成小写即可。',
        reasoningSeconds: 1, sources: [], searchQueries: [], attachments: [], status: 'complete'
      },
      {
        id: 'preview-low-user-notes', role: 'user', content: '把这份笔记里的安排概括成一句话。',
        reasoning: '', sources: [], searchQueries: [], status: 'complete',
        attachments: [{ id: 'preview-notes', name: 'notes.txt', mimeType: 'text/plain', size: 108, status: 'ready' }]
      },
      {
        id: 'preview-low-assistant-notes', role: 'assistant',
        content: '周末上午整理书架并按主题分类，下午去公园散步并顺路买水果。',
        reasoning: '- 我们需要回答中文。用户要求概括笔记安排成一句话。笔记：周末安排 上午整理书架按主题分类，下午公园散步顺路买水果。需要一句话概括。只回复结果？没有明确只回复，但简洁。可以：“周末上午整理书架并按主题分类，下午去公园散步并顺路买水果。”一句话。注意不要提标记。最终只给概括。',
        reasoningSeconds: 1, sources: [], searchQueries: [], attachments: [], status: 'complete'
      }
    ];
  }

  /** Snapshot text only. The reserved .invalid host makes these clearly local fixture links. */
  private static searchSources(): ChatSource[] {
    return [
      {
        id: 'citation:1', title: '灵隐飞来峰景区12月1日起全面免票',
        url: 'https://preview.invalid/west-lake/1', siteName: '西湖风景名胜区管委会', date: '2025/11/20',
        snippet: '杭州西湖景区正式官宣：为满足广大市民游客需求，提升游览体验，经研究决定，自2025年12月1日起，灵隐飞来峰景区（含灵隐寺、永福寺、韬光寺）实行免票政策，开放时间为每日7:30—17:30（17:00停止入园）。'
      },
      {
        id: 'citation:2', title: '2026 西泠印社遊玩指南推薦 | Trip Moments - 總有人說西湖人山人海，但只要找對路線、抓準時間',
        url: 'https://preview.invalid/west-lake/2', siteName: 'Trip.com', date: '2026/08/03',
        snippet: '1. 門票政策（2026最新）✅ 免費景點：斷橋、白堤、蘇堤、湖濱、孤山、花港觀魚、曲院風荷、太子灣。環湖步行可直接進入。'
      },
      {
        id: 'citation:3', title: '官宣：灵隐飞来峰景区12月1日起免票！',
        url: 'https://preview.invalid/west-lake/3', siteName: '杭州市文化广电旅游局', date: '2025/11/20',
        snippet: '11月19日上午，杭州西湖风景名胜区发布通告，宣布自2025年12月1日起，灵隐飞来峰景区（含灵隐寺、永福寺、韬光寺）将免费开放，游客可通过线上预约方式进入景区。这一变化意味着游客无需再支付灵隐飞来峰景区门票。'
      },
      {
        id: 'citation:4', title: '江南の夢、西湖の日没に赴くと本当に心を奪われる | Trip.com 杭州',
        url: 'https://preview.invalid/west-lake/4', siteName: 'Trip.com', date: '2026/08/13',
        snippet: '祝日8時〜17時は奇数・偶数ナンバー制限。環湖の公園と散策路、夕方の西湖を楽しむための遊歩道ガイド。'
      },
      {
        id: 'citation:5', title: 'FAQ - FAQ', url: 'https://preview.invalid/west-lake/5',
        siteName: '杭州市文化广电旅游局', date: '2026/08/15',
        snippet: 'Have no admission fee? A: Hangzhou has many free attractions around West Lake. Some scenic spots and boat services require separate tickets.'
      },
      {
        id: 'citation:6', title: '西湖游船与三潭印月游览指南', url: 'https://preview.invalid/west-lake/6',
        siteName: '西湖游船', date: '2026/08/15', snippet: '三潭印月需乘船登岛，船票、登岛与游览项目根据航线单独售票。'
      },
      {
        id: 'citation:7', title: '杭州西湖环湖步行路线', url: 'https://preview.invalid/west-lake/7',
        siteName: '杭州旅游', date: '2026/08/12', snippet: '断桥、白堤、孤山、苏堤和湖滨串联的环湖步行路线。'
      },
      {
        id: 'citation:8', title: '雷峰塔景区参观须知', url: 'https://preview.invalid/west-lake/8',
        siteName: '雷峰塔景区', date: '2026/08/10', snippet: '景区参观与登塔项目需单独购票，开放安排以景区公告为准。'
      },
      {
        id: 'citation:9', title: '西湖湖滨公园游览信息', url: 'https://preview.invalid/west-lake/9',
        siteName: '杭州旅游', date: '2026/08/09', snippet: '湖滨公共区域与步道免费开放，可步行抵达。'
      },
      {
        id: 'citation:10', title: '苏堤与白堤步行指南', url: 'https://preview.invalid/west-lake/10',
        siteName: 'Trip.com', date: '2026/08/08', snippet: '公共步道连接西湖周边主要露天景点，适合环湖步行。'
      },
      {
        id: 'citation:11', title: '西湖景区交通服务', url: 'https://preview.invalid/west-lake/11',
        siteName: '杭州交通', date: '2026/08/07', snippet: '环湖公交、步行与旅游交通服务的离线样例说明。'
      },
      {
        id: 'citation:12', title: '灵隐飞来峰预约游览说明', url: 'https://preview.invalid/west-lake/12',
        siteName: '西湖风景名胜区管委会', date: '2026/08/06', snippet: '实名预约、入园时间和景区游览注意事项。'
      },
      {
        id: 'citation:13', title: '西湖景区常见问题', url: 'https://preview.invalid/west-lake/13',
        siteName: '杭州市文化广电旅游局', date: '2026/08/05', snippet: '关于环湖免费区域、收费景点与预约方式的常见问题。'
      },
      {
        id: 'citation:14', title: '杭州西湖一日游路线参考', url: 'https://preview.invalid/west-lake/14',
        siteName: 'Trip.com', date: '2026/08/04', snippet: '从断桥出发，沿白堤、苏堤步行至湖滨，按需选择付费游览项目。'
      }
    ];
  }

  private static searchMessages(): ChatMessage[] {
    return [{
      id: 'preview-search-west-lake', role: 'assistant', reasoning: '',
      sources: ChatRenderSamples.searchSources(), searchQueries: ['杭州西湖 门票 官方说明'],
      attachments: [], status: 'complete',
      content: '杭州西湖的**环湖核心区域（如断桥、苏堤、白堤等）是免费开放的，不需要门票**。但景区内部分特定景点或体验项目仍可能收费。\n\n' +
        '### 具体情况\n\n' +
        '- **免费区域**：环湖公园、苏堤、白堤、湖滨等露天景点通常全天免费，直接步行即可进入。[citation:2]\n' +
        '- **收费项目**：雷峰塔、三潭印月（需坐船登岛）等属于单独售票的景点或体验项目，需要另行购票。[citation:2][citation:6]\n' +
        '- **灵隐飞来峰**：根据官方信息，该景区自 **2025年12月1日** 起已实行免票政策，但通常需要提前进行实名预约。[citation:1][citation:3]\n\n' +
        '如果你计划去雷峰塔或坐船登岛，需要我帮你查一下具体的门票价格吗？'
    }];
  }
}
