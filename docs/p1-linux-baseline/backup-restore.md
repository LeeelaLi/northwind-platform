# 备份与恢复演练（P1-09）

## 设计
| 项目 | 值 |
|---|---|
| 目标 | RPO 4 小时 / RTO 1 小时 |
| 数据库备份 | `pg_dump -Fc`（自定义格式，可校验、可选择性恢复），每 3 小时一次（cron `15 */3 * * *`） |
| 文件备份 | /etc/nginx、/etc/orders-app、/opt/orders-app、sshd/fail2ban/netplan 配置，打包 tar.gz |
| 校验 | 备份后 `pg_restore --list` + sha256 |
| 保留 | 7 天（脚本 `find -mtime`） |
| 位置 | VM `/var/backups/orders/`（root 权限）+ **异地副本**：Mac `~/northwind-backups/`（`fetch_backup.sh`） |
| 监控 | `/var/backups/orders/.last_success` + node_exporter 指标 `orders_backup_*`；健康检查超过 4h = CRIT |
| 已知局限 | 逻辑备份不含 WAL，RPO 受备份间隔限制；项目二迁到 Flexible Server 后改用 PITR |

## 恢复演练步骤（记录每一步时间）
```bash
# 1. 备份并拉到 Mac
scripts/ops/fetch_backup.sh
# 2. 记录"事前"行数
ssh orders-onprem "sudo -u postgres psql -d orders -Atc 'select count(*) from orders'"
# 3. 制造事故（模拟误删）
ssh orders-onprem "sudo -u postgres psql -d orders -c 'DELETE FROM order_items WHERE order_id <= 5000; DELETE FROM orders WHERE id <= 5000;'"
curl -s "http://192.168.56.10/reports/summary"        # 数据明显变少
# 4. 恢复并计时（脚本会自己输出耗时和行数）
scp ~/northwind-backups/latest.dump orders-onprem:/tmp/restore.dump
ssh orders-onprem 'time sudo /usr/local/sbin/orders-restore /tmp/restore.dump'
# 5. 验证
scripts/ops/smoke_test.sh
```

## 演练记录（用真实数据填写）
| 项目 | 值 |
|---|---|
| 日期 / 操作人 |  |
| 备份文件大小 |  |
| 备份耗时（orders-backup.log） |  |
| 事故制造时间点 / 发现时间点 |  |
| 恢复耗时（脚本输出） |  |
| 总耗时（从决定恢复到业务验证通过） |  |
| 行数：恢复前 / 事故后 / 恢复后 |  |
| 是否满足 RTO 1h / 数据丢失窗口（≈ 事故前最后一次备份到事故时刻） |  |
| 遇到的问题与改进 |  |

## 结论模板
- 恢复流程可重复，耗时 ___ 分钟，满足/不满足 RTO。
- 最大风险：备份只在同一台 VM 与 Mac 本机；项目二将放到异地存储账户并开启保留策略。
