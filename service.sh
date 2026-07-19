#!/system/bin/sh

MODDIR="${0%/*}"
MOD_NAME=$(basename "${MODDIR}")
count=0
modulesParent="/data/adb/modules"
CheckDeepRecovery="${MODDIR}/.DeepRec"
LOG_FILE="${MODDIR}/logs.txt"
MAX_LOG_SIZE=$((1024 * 1024 * 8))

# 日志输出函数
log_write() {
    echo "[$(date "+%Y年%m月%d日 %H:%M:%S")] $1" >> "${LOG_FILE}"
}

# 日志大小超限则重置
if [ -f "${LOG_FILE}" ]; then
    LOG_SIZE=$(ls -l "${LOG_FILE}" 2>/dev/null | awk '{print $5}')
    if [ -n "${LOG_SIZE}" ] && [ "${LOG_SIZE}" -gt "${MAX_LOG_SIZE}" ]; then
        echo "--- 日志超出大小限制 ---" > "${LOG_FILE}"
    fi
fi

log_write "[Note] 运行环境：Android API $(getprop ro.build.version.sdk)"
log_write "[Note] 模块目录：${MODDIR}"
log_write "[Note] 模块名称：${MOD_NAME}"

if command -v magiskpolicy >/dev/null 2>&1; then
    log_write "[Status] 预配置 sepolicy.rule 生效！"
else
    # magiskpolicy不可用则临时全局关闭 SELinux
    log_write "[Status] 预配置 sepolicy.rule 失效，临时关闭 SELinux！"
    setenforce 0 2>/dev/null
fi

log_write "[Status] 开始监听系统启动状态与音量键事件："

# 核心监听循环
while [ "${count}" -lt 3 ]; do
    # 检查系统是否正常开机
    if [ "$(getprop sys.boot_completed)" = "1" ]; then
        rm -f "${MODDIR}/AutoRec"* 2>/dev/null
        rm -f "${CheckDeepRecovery}" 2>/dev/null
        log_write "[Status] 系统正常启动！"
        echo "------------------------------------------------------------------------------------------------------------------------------" >> "${LOG_FILE}"

        break
    fi

    # 监听 1 秒内的音量键按下事件
    event=$(timeout 1 getevent -qlc 1 2>/dev/null | grep -i "KEY_VOLUME" | grep -iw "DOWN")
    if [ -n "${event}" ]; then
        count=$((count + 1))
    fi
done

# 累计3次按键，触发救砖流程
if [ "${count}" -eq 3 ]; then
    log_write "[Status] 触发 Android 救援服务！"
    
    if [ -f "${CheckDeepRecovery}" ]; then
        # 二级深度恢复模式
        log_write "[Status] 进入二级恢复模式！"
        rm -f "${CheckDeepRecovery}" 2>/dev/null

        # 1. 还原被禁用的系统应用
        rm -f /data/system/users/0/package-restrictions* 2>/dev/null
        log_write "[Status] 已还原系统应用配置！"

        # 2. 禁用所有无障碍服务
        content delete --uri content://settings/secure --where "name='enabled_accessibility_services'" 2>/dev/null
        log_write "[Status] 已禁用所有无障碍服务！"

        # 3. 备份并重置系统持久化prop属性
        rm -f /data/property/bak_persistent_properties 2>/dev/null
        mv -f /data/property/persistent_properties /data/property/bak_persistent_properties 2>/dev/null
        log_write "[Status] 已备份并重置系统 persistent_properties 属性！"

        # 4. 备份并重置系统包缓存
        rm -rf /data/system/package_cache_bak 2>/dev/null
        mv -f /data/system/package_cache /data/system/package_cache_bak 2>/dev/null
        log_write "[Status] 已备份并重置系统包缓存！"
    else
        # 一级基础救砖：禁用所有非自身的Magisk模块，适配Magisk Alpha 30.6模块机制
        log_write "[Status] 进入基础救援模式！"
        # 安全遍历模块目录，避免通配符异常，仅处理目录
        for modulePath in "${modulesParent}"/*; do
            moduleName=$(basename "${modulePath}")
            if [ -d "${modulePath}" ] && [ "${moduleName}" != "${MOD_NAME}" ]; then
                touch "${modulePath}/disable"
                log_write "[Status] 已禁用模块：${moduleName}！"
            fi
        done
        # 创建深度恢复标记，下次触发进入深度模式
        touch "${CheckDeepRecovery}"
        log_write "[Status] 基础救砖完成且已创建深度恢复标记！"
    fi

    log_write "[Status] 已自动重启设备！"
    echo "------------------------------------------------------------------------------------------------------------------------------" >> "${LOG_FILE}"
    # 重启设备
    reboot -f 2>/dev/null || reboot
fi
