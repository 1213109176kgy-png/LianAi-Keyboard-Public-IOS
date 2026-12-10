# 账号永久注销：配套服务端模块

`account-deletion.mjs` 是现有公司账号服务的最小增量，不是完整服务端，也不替换支付模块。

## 接入

在账号服务 `index.mjs` 导入：

```js
import { installAccountDeletion } from './account-deletion.mjs'
```

定义现有 `requireAppUser`、`wrap`、`authRateLimited` 后，注册：

```js
installAccountDeletion(app, { db, save, requireAppUser, wrap, hashWithSalt, authRateLimited })
```

在 `recordModelUsage` 中查到账号后、写入记录前加入 `if (!user) return null`，防止注销前启动的 AI 请求在注销完成后重新写回关联用量。

端点为 `POST /api/app/auth/delete-account`，要求原有 Bearer 登录凭据、当前密码及 `confirmation: "DELETE"`。必须返回 `{ "ok": true, "deleted": true }` 才能向用户宣告成功。处理函数使用 `async`，保证现有 Promise 包装器能将校验错误返回为 JSON。

成功删除账号（含全部 tokens）、所有共用客户端的订阅权益、账号及手机号关联的 AI 用量、活跃记录；保留订单与支付配置。注销影响共用账号的其他客户端，客户端会提示剩余权益失效、不自动退款。付款流程、查单、回调、价格与支付配置均未改动。

当前账号服务的 JSON 存储采用临时文件写入后 rename；本模块保存失败时回滚内存中的四个集合并返回 503，不返回已注销。请求内不记录密码或 token。

## 验证与部署记录

```sh
node --test backend/account-deletion.test.mjs
```

2026-12-02 已在现有服务目录部署模块和上述两处接入改动；服务入口及原数据库备份仅保存在服务器 `/root/lianai-before-account-deletion-20261202/`，不入库。公开 HTTPS 已用一次性测试账号验证错误密码保留账号、正确密码注销、两个 token 同时失效、旧密码不能登录。

备份可能含历史账号资料，恢复时不得直接使已注销账号重新可用。需按隐私请求与恢复操作记录处理，不将备份公开或提交 Git。
