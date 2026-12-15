# northwind-platform

Northwind 内部订单系统 orders-app 的平台代码与运行文档。

| 目录 | 内容 |
|---|---|
| app/ | orders-app（Flask + gunicorn）与数据库 schema/seed |
| ansible/ | 全部服务器配置（roles: base, users, ssh-hardening, firewall, nginx, app, postgres, backup, monitoring-agent） |
| scripts/ | baseline（基线采集）、ops（健康检查/备份拉取/重建）、migration |
| docs/ | 运行文档，项目一见 docs/p1-linux-baseline/ |
| evidence/ | 命令输出与截图（先脱敏再提交） |
| terraform/ containers/ monitoring/ | 项目二至四使用 |

工作流：Issue → 分支 → PR → 合并；提交前缀 feat/fix/docs/ci/chore；PR 描述写 `Closes #N`。
项目一执行手册：docs/p1-linux-baseline/RUNBOOK.md
