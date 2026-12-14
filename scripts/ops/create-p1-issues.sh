#!/usr/bin/env bash
# scripts/ops/create-p1-issues.sh
# 用途:在 northwind-platform 仓库批量创建「项目一」的标签、里程碑和 Issue
# 前置:已安装 gh 并执行过 `gh auth login`；在仓库根目录运行
# 用法:bash scripts/ops/create-p1-issues.sh
set -euo pipefail

MILESTONE="P1 Linux 基线与迁移评估"

echo "==> 当前仓库:"
gh repo view --json nameWithOwner -q .nameWithOwner

echo "==> 创建标签(已存在则忽略)"
mk_label() { gh label create "$1" --color "$2" --description "$3" 2>/dev/null || true; }
mk_label "project-1"  "1d76db" "项目一:Linux 基线"
mk_label "ansible"    "e99695" "Ansible role / playbook"
mk_label "app"        "0e8a16" "orders-app"
mk_label "drill"      "d93f0b" "故障演练"
mk_label "perf"       "fbca04" "性能排查"
mk_label "docs"       "0075ca" "文档 / 证据"
mk_label "infra"      "5319e7" "VM / 基础设施"
mk_label "migration"  "bfd4f2" "迁移评估"

echo "==> 创建里程碑"
gh api "repos/{owner}/{repo}/milestones" -f title="$MILESTONE" \
  -f description="Ubuntu 24.04 基线 + Ansible 一键重建 + 故障演练 + 迁移评估包" >/dev/null 2>&1 || true

new_issue() {
  # $1 标题  $2 标签(逗号分隔)  $3 正文
  gh issue create --title "$1" --label "$2" --milestone "$MILESTONE" --body "$3"
}

new_issue "P1-01 搭建 Ubuntu 24.04 VM 并配置静态 IP" "project-1,infra" "$(cat <<'EOF'
## 目标
创建名为 vm-orders-onprem-01 的 Ubuntu Server 24.04 虚拟机, 静态 IP, 可从宿主机 SSH 登录。

## 验收标准
- [ ] VM 规格记录:vCPU / 内存 / 磁盘(建议 2 vCPU / 4GB / 40GB)
- [ ] netplan 静态 IP, 宿主机可 ping / SSH
- [ ] 已创建 VM 快照 `clean-install`
- [ ] 步骤与截图写入 docs/p1-linux-baseline/01-vm-setup.md, evidence/ 存截图
EOF
)"

new_issue "P1-02 初始化 northwind-platform 目录骨架与 Ansible 工程" "project-1,ansible,docs" "$(cat <<'EOF'
## 目标
建立仓库目录、.gitignore、ansible.cfg、inventory、roles 骨架。

## 验收标准
- [ ] 目录:app/ ansible/ terraform/ containers/ monitoring/ scripts/ docs/ diagrams/ evidence/
- [ ] .gitignore 覆盖 *.tfstate、*.tfvars、.vault_pass、*.pem、.env
- [ ] `ansible all -m ping` 成功
- [ ] 通过 PR 合并到 main
EOF
)"

new_issue "P1-03 编写极简 orders-app(Flask + gunicorn)" "project-1,app" "$(cat <<'EOF'
## 目标
几个查询接口 + /health, 连接 PostgreSQL。

## 验收标准
- [ ] GET /health(含数据库连通性)
- [ ] GET /orders、GET /orders/<id>、GET /customers/<id>/orders
- [ ] 配置全部来自环境变量, 无硬编码密码
- [ ] 本地 gunicorn 可运行；含种子数据脚本
EOF
)"

new_issue "P1-04 Ansible role:base + users(3 类用户角色)" "project-1,ansible" "$(cat <<'EOF'
## 验收标准
- [ ] base:时区、NTP、基础包、主机名、unattended-upgrades
- [ ] users:admin / ops / auditor 三类用户与 sudo 权限边界(auditor 只读)
- [ ] 幂等:第二次运行 changed=0
EOF
)"

new_issue "P1-05 Ansible role:ssh-hardening + firewall(UFW) + fail2ban" "project-1,ansible" "$(cat <<'EOF'
## 验收标准
- [ ] 仅密钥登录、禁 root 登录、禁密码
- [ ] UFW 默认拒绝入站, 仅放行 22/80/443(22 限制来源)
- [ ] fail2ban sshd jail 生效, 演示封禁与解封
- [ ] 修改 sshd 配置前先 `sshd -t` 校验, 防止锁死自己
EOF
)"

new_issue "P1-06 Ansible role:nginx(反向代理)" "project-1,ansible" "$(cat <<'EOF'
## 验收标准
- [ ] 反向代理到 gunicorn(unix socket 或 127.0.0.1:8000)
- [ ] 配置变更先 `nginx -t` 再 reload(handler)
- [ ] access/error 日志路径规范
EOF
)"

new_issue "P1-07 Ansible role:app(部署 orders-app + systemd)" "project-1,ansible,app" "$(cat <<'EOF'
## 验收标准
- [ ] 专用系统用户、venv、代码目录、环境文件(权限 0640)
- [ ] systemd unit:自动重启、日志进 journald
- [ ] 密钥用 ansible-vault, 不入库明文
EOF
)"

new_issue "P1-08 Ansible role:postgres(自建数据库作为现状)" "project-1,ansible" "$(cat <<'EOF'
## 验收标准
- [ ] 安装 PostgreSQL、创建库/用户/权限、仅本机或指定来源监听
- [ ] 种子数据导入, orders-app 可读写
- [ ] 记录版本、参数(shared_buffers 等)供迁移评估使用
EOF
)"

new_issue "P1-09 Ansible role:backup + 恢复演练(记录耗时)" "project-1,ansible,drill" "$(cat <<'EOF'
## 验收标准
- [ ] cron:pg_dump + 配置/文件备份, 保留策略(如 7 天)
- [ ] 备份脚本带校验与日志, 失败返回非 0
- [ ] 恢复演练:在干净环境恢复, 记录耗时(对照 RTO 1h / RPO 4h)
- [ ] 文档:docs/p1-linux-baseline/backup-restore.md
EOF
)"

new_issue "P1-10 健康检查脚本 + 日志与 logrotate" "project-1,docs" "$(cat <<'EOF'
## 验收标准
- [ ] scripts/ops/healthcheck.sh: 服务状态、端口、/health、磁盘、证书/备份新鲜度
- [ ] 退出码规范(0 正常 / 1 警告 / 2 严重)
- [ ] app 与 nginx 的 logrotate 配置由 Ansible 下发并验证
EOF
)"

new_issue "P1-11 Ansible role: monitoring-agent + 基线指标采集" "project-1,ansible,migration" "$(cat <<'EOF'
## 验收标准
- [ ] 部署 node_exporter(或等价 agent)
- [ ] 采集 CPU / 内存 / 磁盘 / 网络 / 连接数基线(空闲与压测两种)
- [ ] 数据存入 evidence/baseline/, 供迁移评估包引用
EOF
)"

new_issue "P1-12 故障演练 1-2: Nginx 配置错误、磁盘写满" "project-1,drill" "$(cat <<'EOF'
格式:现象 → 排查 → 根因 → 修复 → 预防。
- [ ] 演练 1 Nginx 配置错误
- [ ] 演练 2 磁盘写满
- [ ] 写入 docs/p1-linux-baseline/drills/, 含命令输出证据
EOF
)"

new_issue "P1-13 故障演练 3-5: 端口占用、权限错误、UFW 误封" "project-1,drill" "$(cat <<'EOF'
- [ ] 演练 3 端口占用
- [ ] 演练 4 权限错误
- [ ] 演练 5 UFW 误封(含控制台/快照恢复路径)
- [ ] 每份均为 现象→排查→根因→修复→预防
EOF
)"

new_issue "P1-14 性能排查记录 x3(CPU / 内存 / IO)" "project-1,perf" "$(cat <<'EOF'
- [ ] 制造负载(stress-ng / pgbench / fio)
- [ ] 使用 top/htop、vmstat、free、iostat、pidstat、ss 定位
- [ ] 3 份记录:现象、指标证据、结论、优化建议
EOF
)"

new_issue "P1-15 迁移评估包(基线、资源与依赖清单、停机窗口建议)" "project-1,migration,docs" "$(cat <<'EOF'
## 验收标准
- [ ] 基线指标汇总
- [ ] 资源清单: CPU/内存/磁盘/数据量/连接数
- [ ] 依赖清单: OS 包、Python 依赖、端口、外部访问、定时任务
- [ ] 停机窗口建议:对照 ≤30 分钟、周日 02:00–04:00, 写出切换步骤估时
- [ ] 初步 Azure 规格建议(供项目二使用)
EOF
)"

new_issue "P1-16 重建验收: 删除 VM → Ansible 重建 → 恢复数据(记录 N 分钟)" "project-1,drill,ansible" "$(cat <<'EOF'
## 验收标准
- [ ] 删除 VM 后, 从最小系统起, 一条命令跑完 site.yml
- [ ] 恢复数据, /health 与业务接口通过
- [ ] 记录总耗时与每阶段耗时, 写入 docs/p1-linux-baseline/rebuild-acceptance.md
EOF
)"

new_issue "P1-17 项目一总结并同步到 northwind-portfolio" "project-1,docs" "$(cat <<'EOF'
- [ ] 成果摘要、架构图、关键证据链接
- [ ] 复盘:问题、改进、对项目二的输入
EOF
)"

echo "==> 完成。查看: gh issue list --milestone \"$MILESTONE\""