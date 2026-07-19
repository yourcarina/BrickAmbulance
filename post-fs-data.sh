#!/system/bin/sh
MODDIR=${0%/*}
# 安全统计计数文件数量，抑制无匹配时的报错
AutoRec_Count=$(ls -1 "${MODDIR}/AutoRec"* 2>/dev/null | wc -l)

if [ "$AutoRec_Count" -ge 3 ]; then
    # 时间戳备份 ADB 目录
    if [ -d "/data/adb" ]; then
        mv -f /data/adb /data/adb_bak_$(date +%Y%m%d_%H%M%S)
    fi
    # 清理计数文件，避免循环触发
    rm -f "${MODDIR}/AutoRec"* 2>/dev/null
else
    # 新建单次开机的计数文件
    touch "${MODDIR}/$(mktemp -u AutoRec.XXXX)"
fi
