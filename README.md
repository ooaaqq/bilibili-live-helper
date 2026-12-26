# Bilibili Live Helper

单账户直播任务应用，原生 Rust 程序。开发工具由 infra 根 `nix develop .#bilibili-live-helper` 提供。

The release build uses the Cargo manifests and `src/`. The checks also
include `tests/` and `config.example.yaml` for offline fixture coverage.

## 配置与命令

复制 `config.example.yaml` 为私有 `config.yaml`。`include_uids` 是主播清单，
`watch_uids` 是其中按优先级排列的观看清单；所有间隔和任务数量必须明确填写。
未知或重复字段、重复 UID、无效类型和超范围参数会阻止启动。access key
保存在单独文件。

```sh
cargo run -- check
cargo run -- run
./scripts/check.sh
```

程序提供 `run`、`check` 和 `import-state <JSON 文件>` 子命令。 `import-state`
仅接受版本 4 的任务导出，并拒绝覆盖已有进度；导入在单个事务中完成。

| 参数                | 环境变量                               | 默认值              |
| ------------------- | -------------------------------------- | ------------------- |
| `--config`          | `BILIBILI_LIVE_HELPER_CONFIG`          | `config.yaml`       |
| `--access-key-file` | `BILIBILI_LIVE_HELPER_ACCESS_KEY_FILE` | `access_key`        |
| `--database`        | `BILIBILI_LIVE_HELPER_DATABASE`        | `data/state.sqlite` |

ntfy 配置包含 JSON 发布接口的 `server`、`topic` 和可选
`token`。不打印凭据或原始接口响应。

单个直播间未知时只暂停该房间。全部直播间未知时按整轮故障计数。

## 调度与持久状态

调度器等待最近的任务、通知重试、直播间轮询、观看心跳或上海时区的午夜。
LEF 开播信号可以提前唤醒轮询。进程启动和跨日时检查持久化日期。

一个调度循环拥有 SQLite
状态和账户请求队列，批量获取直播状态，按到期时间执行点赞、弹幕和观看。
不同直播间各自维护互动进度；弹幕同时遵守全局最小间隔。
点赞和观看仅在直播中进行。关播与轮播都可以安排弹幕。
每条弹幕发送前重新查询房间状态；查到开播、状态未知或房间变更时，
暂停该房间的弹幕，等下次正常轮询确认关播或轮播再恢复。
正常下播与状态未知分开记录，缺项恢复不会被误判为重新开播，也不会重置每日额度。
观看仅占一个位置，按 `watch_uids` 顺序分配，完成或下播后交给下一个目标。
心跳使用稳定会话身份、接口提供的实际分区和已等待的时间，不把网络延迟算成观看时长。
上海时间午夜切换日期并生成观看汇总；轮询失败时暂停直播任务。

副作用请求前在 SQLite 事务内检查并记录额度、单房间间隔和全局弹幕间隔，
确认成功后增加已确认进度。每日配置数量是**尝试上限**：明确 API 拒绝也占次数；
连接异常、超时和无法解析的响应视为结果不确定，不重复该次请求。
只有跨午夜取消、确定未发送的请求释放额度。通知区分确认成功与未确认，不把拒绝算作成功。
崩溃或重启后，未确认预约仍然占用任务额度，防止重复点赞、发送弹幕或上报观看。
请求完成后再延长间隔，避免排队和网络耗时缩短实际发送间隔；重启不重置额度，
午夜只重置每日额度，不清除单房间或全局间隔。弹幕内容仍随机选择 `[花]` 或
`[比心]`。 GET 只对明确的暂时性传输故障和 HTTP 500/502/503/504 最多尝试三次；429
和 API 拒绝不即时重试。

wreq 与 wreq-util 提供 Chrome131 TLS/HTTP2
配置和长连接池，应用不实现浏览器指纹协议。 点赞、弹幕和 mobileHeartBeat 保留
Android 应用协议签名。

通知与对应状态一起提交到 SQLite。只确认 HTTP 2xx，失败按 30 秒到 15 分钟退避。
认证失败立即提醒，其他轮询故障连续三轮后提醒。健康通知只保留当前状态，
仅已确认送达的故障才生成恢复通知。ntfy 发布不能保证严格只投递一次。

## 构建与生产

运行 `nix build ../../infra#bilibili-live-helper --override-input bilibili-live-helper .` 构建服务，使用 Cargo 执行格式检查、Clippy 和测试。部署仓库锁定本项目的 Git 提交，使用默认包。

状态 schema 2 会原子升级 schema 1，保留当日进度、开播状态和通知；全局间隔用原有
单房间最晚到期时间保守初始化。部署前停服备份数据库及 WAL；旧版本不能读取 schema
2。
历史已回退的明确拒绝次数没有记录，无法追溯补计。升级不改凭据、白名单或任务参数。

Cargo.lock 固定依赖。`scripts/check.sh` 在本仓库运行格式、严格 Clippy
和行为测试，独立于 fleet。 源码禁止 unsafe、unwrap、expect、panic
和未完成实现；wreq 同时负责账户与通知 HTTP 请求。

GitHub Actions 检查 main/master 和 PR；推送与 Cargo.toml 版本一致的 `vX.Y.Z` tag
后， 检查通过才构建并发布 `bilibili-live-helper-X.Y.Z-x86_64-linux.tar.gz` 和
SHA-256。 发布包面向 Ubuntu 24.04 glibc，使用 SQLite 动态库；NixOS
消费方负责适配动态加载器、SQLite 和 CA 证书。

```sh
./scripts/check.sh
# 更新 Cargo.toml/Cargo.lock 中的版本并提交后
tag="v$(cargo read-manifest | jq -r .version)"
git tag "$tag"
git push origin HEAD "$tag"
```

发布 tag 与资产不覆盖；修正发布时递增版本。生产安装版本、systemd 和凭据由 fleet
管理。 Nix 提供二进制与必需启动配置；数据库、凭据和通知队列由应用管理。

### LEF 场次标记

可选的 `lef` 配置接受 HTTPS `server` 与一个 `room_id`，该房间须同时在助手
监控名单及 LEF 采集范围内。通过 `BILIBILI_LIVE_HELPER_LEF_TOKEN_FILE` 指定令牌文件，
文件内容为令牌或 `ADMIN_TOKEN=…`。使用 systemd 凭据传入。

启动时记录已观察到的房间状态。检测到下一次开播时，上传一个包含
各 100 元的 SC 和礼物标记的 LCA。标记按本场开播时间排列，正文使用本场的北京时间月日。
两个标记的用户名为空，粉丝牌为已点亮的 GOGO队 99 级，头像取 LEF 同域的
`/marker-avatar.png`。两条标记可能计入控制台统计。
助手会先保存已经处理的开播时间，再尝试上传。重启、重复轮询或上传结果不明确时，
同一场不会自动重发。上传失败可从日志核对。

可在 `lef.bridge` 指定 LEF Event Bridge WebSocket 地址。助手只接受指定房间的真实开播事件，
收到后立即触发原有的 HTTP 状态查询。定期轮询继续运行，上传和场次去重共用原有逻辑。
