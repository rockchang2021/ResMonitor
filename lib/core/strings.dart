/// 界面集中文案。页面与组件不得各自硬编码重复说法。
library;

const String kAppTitle = '资源监视器';

// 导航
const String kNavOverview = '概览';
const String kNavCpu = 'CPU';
const String kNavMemory = '内存';
const String kNavDisk = '磁盘';
const String kNavGpu = '显卡';
const String kNavNetwork = '网络';
const String kNavProcesses = '进程';
const String kNavSettings = '设置';

const String kPageOverviewSubtitle = '一眼掌握整机实时状态';
const String kPageCpuSubtitle = '总使用率、逐核与负载';
const String kPageMemorySubtitle = '物理内存与交换空间';
const String kPageDiskSubtitle = '挂载点容量与读写';
const String kPageGpuSubtitle = '检测途径、设备读数与不可用原因';
const String kPageNetworkSubtitle = '接口速率、地址与汇总';
const String kPageProcessesSubtitle = '只读进程列表与整机 CPU 占比';
const String kPageSettingsSubtitle = '主题、采样、历史与显示范围';

// 刷新状态
const String kStatusLoading = '连接中';
const String kStatusLive = '实时';
const String kStatusStale = '数据已过期';
const String kStatusError = '采样失败';

// 加载 / 错误 / 空状态
const String kLoadingFirstSample = '正在采集首份数据…';
const String kStaleBannerTitle = '数据已过期';
const String kLastSuccessLabel = '最近成功';
const String kErrorBannerTitle = '采样失败';
const String kRetry = '立即重试';
const String kAccumulatingHistory = '正在积累历史数据…';
const String kAccumulatingDeviceHistory = '正在积累该设备的历史数据';

const String kEmptyDisksTitle = '无可用磁盘数据';
const String kEmptyDisksMessage = '当前没有可见挂载点，可在设置中开启“显示全部挂载点”。';
const String kEmptyNetworksTitle = '未发现网络接口';
const String kEmptyNetworksMessage = '系统没有返回可显示的网络接口。';
const String kEmptyProcessesTitle = '无法读取进程列表';
const String kEmptyProcessesMessage = '系统没有返回可显示的进程。';
const String kNoProcessMatchTitle = '没有匹配的进程';
const String kNoProcessMatchMessage = '调整搜索关键字或清空搜索框。';
const String kEmptyGpuTitle = '未检测到可用显卡数据';
const String kEmptyGpuMessage = '下方列出各检测途径的原因，应用会随轮询自动重试。';
const String kEmptyCpuCoresTitle = '无法读取 CPU 核心信息';
const String kEmptyCpuCoresMessage = '当前快照没有逐核使用率数据。';
const String kEmptyMemoryTitle = '无法读取内存信息';
const String kEmptyMemoryMessage = '当前快照没有有效的内存总量。';
const String kEmptySwitch = '未启用交换空间';
const String kNoDiskIoData = '系统未提供磁盘读写计数';

// 未知值原因
const String kReasonWaitingNextSample = '等待下一次采样';
const String kReasonNoValidDelta = '本次未取得有效差值（计数重置或采样间隔异常）';
const String kReasonSystemNotProvided = '系统未提供该读数';
const String kReasonProcessCpuUnknown = '首次采样或进程信息不可读';
const String kReasonProcessMemoryUnknown = '无权限或系统未提供内存读数';
const String kReasonGpuFieldUnknown = '驱动未提供该读数或当前不可读';
const String kReasonUnknown = '当前数值未知';

String rateUnknownReason(int successCount) =>
    successCount < 2 ? kReasonWaitingNextSample : kReasonNoValidDelta;

// 通用术语
const String kUnknownHost = '未知主机';
const String kUnknownSystem = '未知系统';
const String kUnknownDevice = '未知设备';
const String kSystemNotProvided = '系统未提供';
const String kNoAddress = '无地址';
const String kLoopbackTag = '回环';
const String kPseudoFsTag = '伪文件系统';
const String kDuplicateMountTag = '重复挂载';
const String kReadOnlyTag = '只读';
const String kRemovableTag = '可移动';
const String kUp = '已启用';
const String kDown = '未启用';
const String kLinkUnknown = '状态未知';
const String kGpuStaleTag = '读数已过期';

// 指标标签
const String kLabelCpuUsage = 'CPU 使用率';
const String kLabelMemory = '内存';
const String kLabelDisk = '磁盘';
const String kLabelGpu = '显卡';
const String kLabelNetwork = '网络';
const String kLabelHost = '主机信息';
const String kLabelTrend = '资源趋势';
const String kLabelTopProcesses = 'CPU 占用前 5 进程';
const String kLabelLogicalCores = '逻辑核心';
const String kLabelPhysicalCores = '物理核心';
const String kLabelUptime = '运行时长';
const String kLabelSystemVersion = '系统版本';
const String kLabelKernel = '内核版本';
const String kLabelTotalMemory = '总内存';
const String kLabelUsedMemory = '已用';
const String kLabelAvailableMemory = '可用';
const String kLabelSwap = '交换空间';
const String kLabelFrequency = '平均频率';
const String kLabelLoad1 = '1 分钟负载';
const String kLabelLoad5 = '5 分钟负载';
const String kLabelLoad15 = '15 分钟负载';
const String kLabelPerCore = '逐逻辑核心';
const String kLabelCore = '核心';
const String kLabelMemoryFormula = '口径：已用 = 总量 − 可用（含可回收缓存）';
const String kLabelMemoryHistory = '内存占比趋势';
const String kLabelCpuHistory = 'CPU 趋势';
const String kLabelDiskDetails = '磁盘详情';
const String kLabelDiskTrend = '读写速率趋势';
const String kLabelReadRate = '读取速率';
const String kLabelWriteRate = '写入速率';
const String kLabelTotalSpace = '总容量';
const String kLabelUsedSpace = '已用容量';
const String kLabelAvailableSpace = '可用容量';
const String kLabelNetSummary = '网络汇总';
const String kLabelNetTrend = '网络趋势';
const String kLabelDownRate = '下行';
const String kLabelUpRate = '上行';
const String kLabelReceivedTotal = '累计接收';
const String kLabelTransmittedTotal = '累计发送';
const String kLabelInterfaceStatus = '链路状态';
const String kLabelAddresses = '地址';
const String kLabelGpuUtilization = '利用率';
const String kLabelGpuMemory = '显存';
const String kLabelGpuTemperature = '温度';
const String kLabelGpuPower = '功耗';
const String kLabelGpuFan = '风扇';
const String kLabelGpuMemoryTotal = '显存总量';
const String kLabelGpuHistory = '显卡趋势';
const String kLabelProviderStatus = '检测途径';
const String kLabelProcessCount = '进程总数';
const String kLabelProcessCpuNote = 'CPU 口径：整机占比，单核满载 = 100% / 逻辑核心数';
const String kLabelPid = 'PID';
const String kLabelName = '名称';
const String kLabelCpuPercent = 'CPU 占比';
const String kLabelMemoryColumn = '内存';
const String kLabelSearchProcess = '按名称或 PID 搜索';
const String kLabelGpuMemoryHistory = '显存占比';
const String kLabelGpuUtilHistory = '利用率';

// 设置
const String kSettingsAppearance = '外观';
const String kSettingsTheme = '主题';
const String kThemeSystem = '跟随系统';
const String kThemeLight = '浅色';
const String kThemeDark = '深色';
const String kSettingsSampling = '采样与历史';
const String kSettingsSampleInterval = '采样间隔';
const String kSettingsHistoryWindow = '历史窗口';
const String kSettingsDisplay = '显示范围';
const String kSettingsIncludeLoopback = '汇总计入回环接口';
const String kSettingsShowAllMounts = '显示全部挂载点';
const String kSettingsShowAllMountsHint = '包含伪文件系统与重复挂载';
const String kSettingsAbout = '关于';
const String kSettingsMetricsNote = '内存口径：已用 = 总量 − 可用；进程 CPU 为整机占比；磁盘读写与网络速率为两次采样差值。';
const String kSettingsPrivacyNote = '仅本机只读监控，无遥测与外部网络请求。';
const String kSettingsVersion = '版本 1.0.0';
const String kSettingsSaveFailed = '设置保存失败，本次会话仍生效';

String sampleIntervalLabel(int ms) {
  final seconds = ms / 1000;
  return seconds == seconds.roundToDouble()
      ? '${seconds.round()} 秒'
      : seconds.toStringAsFixed(1);
}

String historyWindowLabel(int seconds) {
  return seconds >= 300 ? '5 分钟' : '$seconds 秒';
}

// GPU provider 状态
const String kGpuProviderAvailable = '可用';
const String kGpuProviderNoDevice = '未发现设备';
const String kGpuProviderDriverUnavailable = '驱动不可用';
const String kGpuProviderPermissionDenied = '权限不足';
const String kGpuProviderUnsupported = '当前系统不支持';
const String kGpuProviderError = '初始化错误';

// 概览
const String kOverviewGpuNoData = '未检测到可用显卡数据';
const String kOverviewGpuPrimary = '首张可用设备';
const String kOverviewDiskNone = '无可用磁盘数据';
const String kOverviewTrendCpu = 'CPU';
const String kOverviewTrendMemory = '内存';
const String kOverviewTrendNetwork = '网络';
const String kOverviewTrendVram = '显存';
const String kOverviewDown = '下行';
const String kOverviewUp = '上行';
const String kLabelMemoryUsage = '内存占用';
const String kLabelGpuMemoryUsage = '显存占比';
const String kLabelGpuVram = '显存';
