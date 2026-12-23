# 用两份预测文件比较同一批样本

旧版预测先完成了 `s2`，新版预测却先完成了 `s1`。按行拼接会把“换货”算到购物样本上。使用 `--join` 可以按 `id` 逐条配对，保留旧版样本的顺序和每个预测列表原来的排名。

## 复现一次顺序颠倒的评测

在项目根目录运行以下 Bash 命令。示例用新建的临时目录存放两份合成数据。

```bash
moon build --release --target js
APP=_build/js/release/build/tagdiff-moonbit.js
WORK=$(mktemp -d)
cat > "$WORK/base.jsonl" <<'BASE'
{"id":"s2","slice":"购物","gold":["退款","物流"],"base":["退款","物流"]}
{"id":"s1","slice":"售后","gold":["换货"],"base":[]}
BASE
cat > "$WORK/trial.jsonl" <<'TRIAL'
{"id":"s1","trial":["换货"]}
{"id":"s2","trial":["退款","查件","物流"]}
TRIAL
node "$APP" 2 --join "$WORK/trial.jsonl" < "$WORK/base.jsonl"
```

预期报告包含两条样本，购物组排在售后组前面。取前两项时，`s2` 漏掉“物流”，新增误召“查件”，`s1` 找回“换货”。两个版本各命中 2 个正确标签，总召回率都为 2/3。查看漏召的排名即可发现，“物流”仍在新版列表的第三位。

```bash
node "$APP" 2 --join "$WORK/trial.jsonl" --explain-drops < "$WORK/base.jsonl"
```

## 验证配对是否完整

把新版文件截成一行，只保留 `s1`。工具应报告旧版第 1 行在新版中缺失并返回退出码 2，不打印部分评测报告。

```bash
head -n 1 "$WORK/trial.jsonl" > "$WORK/incomplete.jsonl"
node "$APP" 2 --join "$WORK/incomplete.jsonl" < "$WORK/base.jsonl"
echo "$?"
```

| 输入 | 必填字段 | 约定 |
| --- | --- | --- |
| 标准输入 | `id`、`slice`、`gold`、`base` | 以这里的真值、分组和行序为准 |
| `--join` 后的文件 | `id`、`trial` | 每个样本恰好一行，行序任意 |

- 两份文件均为 UTF-8 JSONL，至少各有一条数据。空白行跳过，错误行号从 1 开始且包含空白行。
- `id` 和 `slice` 为非空字符串。每份文件里的 ID 必须唯一，双方的 ID 集合必须相同。按 JSON 解码后的字符串区分大小写。重复 ID 会标明第一次和再次出现的位置。
- `gold`、`base`、`trial` 均为字符串数组。无预测时显式提供空数组 `[]`。漏传整条样本会报错。所有标签均会在截断前检查，包括排在 K 之后的候选。
- 缺字段、额外字段、重复 JSON 键、数组内重复标签、空字符串和含不安全控制符或首尾带空白的值均会报错。定位信息使用 `base` 或 `trial` 和物理行号，不回显输入值。正常报告可能包含样本 ID、分组和标签。
- 两份输入和合并结果在内存中处理。纯函数 `align_inputs` 成功时返回一份五字段 JSONL，最后一行也以换行符结束。命令行将它直接交给 `compare`，标准输出仍是评测报告。
