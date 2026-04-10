#!/usr/bin/env bash
# add_port.sh - 为指定的 sing-box inbound 配置文件创建额外端口的副本
# 并直接输出可粘贴到 Clash proxies 配置块的节点信息
#
# 用法：
#   bash add_port.sh <源inbound配置文件> <新端口>
#
# 示例（测试 xtls-reality，端口 8911）：
#   bash add_port.sh /etc/sing-box/conf/11_xtls-reality_inbounds.json 8911

set -e

SING_BOX_DIR="/etc/sing-box"
PROXIES_FILE="${SING_BOX_DIR}/subscribe/proxies"

# --- 参数检查 ---
SOURCE_FILE="$1"
NEW_PORT="$2"

if [[ -z "$SOURCE_FILE" || -z "$NEW_PORT" ]]; then
  echo "用法: bash add_port.sh <源配置文件路径> <新端口>"
  echo "示例: bash add_port.sh /etc/sing-box/conf/11_xtls-reality_inbounds.json 8911"
  exit 1
fi

if [[ ! -f "$SOURCE_FILE" ]]; then
  echo "错误: 源文件不存在: $SOURCE_FILE"
  exit 1
fi

if ! [[ "$NEW_PORT" =~ ^[0-9]+$ ]] || (( NEW_PORT < 100 || NEW_PORT > 65535 )); then
  echo "错误: 端口号必须在 100-65535 之间"
  exit 1
fi

# --- 从源文件名中提取协议名和原端口 ---
SOURCE_BASENAME=$(basename "$SOURCE_FILE")
ORIGINAL_NUM="${SOURCE_BASENAME%%_*}"                         # e.g. 11
PROTOCOL_PART="${SOURCE_BASENAME#${ORIGINAL_NUM}_}"           # e.g. xtls-reality_inbounds.json
PROTOCOL_NAME="${PROTOCOL_PART%%_inbounds.json}"              # e.g. xtls-reality

OLD_PORT=$(grep '"listen_port"' "$SOURCE_FILE" | head -1 | grep -oE '[0-9]+')
if [[ -z "$OLD_PORT" ]]; then
  echo "错误: 无法从源文件中读取 listen_port"
  exit 1
fi

# --- 生成新的 inbound 配置文件 ---
CONF_DIR=$(dirname "$SOURCE_FILE")
NEW_FILENAME="9${ORIGINAL_NUM}_${PROTOCOL_NAME}-2_inbounds.json"
DEST_FILE="${CONF_DIR}/${NEW_FILENAME}"

sed \
  -e "s/\"listen_port\":${OLD_PORT}/\"listen_port\":${NEW_PORT}/" \
  -e "s/\"tag\":\"\\(.*\\) ${PROTOCOL_NAME}\"/\"tag\":\"\\1 ${PROTOCOL_NAME}-2\"/" \
  "$SOURCE_FILE" > "$DEST_FILE"

echo "✅ 新 inbound 配置文件已生成："
echo "   ${DEST_FILE}"
echo ""

# --- 从 proxies 文件中找到对应节点行，替换端口和名字，输出 Clash 节点配置 ---
if [[ ! -f "$PROXIES_FILE" ]]; then
  echo "⚠️  未找到 proxies 文件 (${PROXIES_FILE})，无法生成 Clash 节点信息。"
  echo "   请在客户端手动填写节点参数，端口为 ${NEW_PORT}，其余与原节点相同。"
  exit 0
fi

# 在 proxies 文件中查找含有 "原协议名" 且 "port: 原端口" 的那一行
CLASH_LINE=$(grep "\"[^\"]*${PROTOCOL_NAME}\"" "$PROXIES_FILE" | grep "port: ${OLD_PORT}" | head -1)

if [[ -z "$CLASH_LINE" ]]; then
  echo "⚠️  在 proxies 文件中未找到协议 [${PROTOCOL_NAME}] 端口 [${OLD_PORT}] 的匹配行。"
  echo "   请手动检查 ${PROXIES_FILE}"
  exit 0
fi

# 提取原节点名（name 字段的值）
OLD_NAME=$(echo "$CLASH_LINE" | grep -oP '(?<=name: ")[^"]+')

# 替换：端口 + 节点名（加 -2 后缀）
NEW_LINE=$(echo "$CLASH_LINE" \
  | sed "s/port: ${OLD_PORT}/port: ${NEW_PORT}/" \
  | sed "s/name: \"${OLD_NAME}\"/name: \"${OLD_NAME}-2\"/")

echo "======================================"
echo "📋 复制以下内容，粘贴到 Clash proxies 配置块中："
echo "======================================"
echo ""
echo "$NEW_LINE"
echo ""
echo "======================================"
echo ""
echo "⚡ 生效步骤："
echo "   1. systemctl restart sing-box"
echo "   2. 将上面的节点信息粘贴到你的 Clash 配置 proxies 列表中"
echo "   3. 将该节点名 [${OLD_NAME}-2] 加入到需要的 proxy-groups 中"
