#!/bin/sh
# ==================================================================
#  中国海洋大学校园网自动登录 - LuCI 插件 一键安装脚本
#  文件编码：UTF-8（无 BOM），换行符：LF
#
#  安装：sh install-OUC-NetLogin.sh
#  卸载：sh install-OUC-NetLogin.sh uninstall
# ==================================================================
#  安装内容：
#    /etc/config/ouc_autologin                     配置
#    /usr/sbin/ouc-autologin                       登录守护进程
#    /etc/init.d/ouc-net-autologin                 开机自启（procd）
#    /usr/lib/lua/luci/controller/ouc_autologin.lua    菜单入口
#    /usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua  基本设置
#    /usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua   自动登录与掉线检测
#    /usr/lib/lua/luci/view/ouc_autologin/log.htm         登录日志
#    /usr/lib/lua/luci/view/ouc_autologin/update.htm      检查更新
#    /usr/lib/ouc_autologin/version                       版本号
#    /usr/lib/ouc_autologin/update.urls                   在线更新地址
#    /usr/lib/ouc_autologin/selfupdate.sh                 在线升级执行脚本
# ==================================================================

export LC_ALL=C

# ---------------- 版本信息 ----------------
# 发布新版本时只需修改下面两行：
#   OUC_VERSION       语义版本号
#   OUC_RELEASE_DATE  该版本的最后修改时间
# 两者拼接为完整版本号（如 1.1.202612041530），供 LuCI 显示与在线更新比对。
OUC_VERSION="1.1"
OUC_RELEASE_DATE="2026-12-04 22:15"
OUC_VERSION_FULL="${OUC_VERSION}.$(printf '%s' "$OUC_RELEASE_DATE" | tr -cd '0-9')"

# ---------------- 在线更新地址 ----------------
# 每行一个地址，按顺序尝试，第一个可用的即生效。
# 修改仓库名 / 分支时只改这里，LuCI 检查更新与后台升级脚本都会自动读取。
# 要求：仓库公开（public）、脚本位于仓库根目录且文件名不变。
# 说明：第 1 行是 GitHub 官方源；其余为 CDN / 第三方加速，可用性会变化，失败会自动跳过。
# 形如 https://前缀/https://raw.githubusercontent.com/... 的代理，需保留中间的完整原始地址。
OUC_UPDATE_URLS="https://raw.githubusercontent.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://cdn.jsdelivr.net/gh/jiange6666/OUC_Network@main/install-OUC-NetLogin.sh
https://raw.githack.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://cdn.statically.io/gh/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://ghfast.top/https://raw.githubusercontent.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://gh-proxy.com/https://raw.githubusercontent.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://ghproxy.net/https://raw.githubusercontent.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh
https://raw.gitmirror.com/jiange6666/OUC_Network/main/install-OUC-NetLogin.sh"

# ---------------- 编码自检（被 GB18030 保存时自动转换后重跑） ----------------
utf8_ok() {
	LC_ALL=C awk '
	BEGIN { for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i }
	function byte(s, i) { return (i <= length(s)) ? ord[substr(s, i, 1)] + 0 : -1 }
	{
		for (i = 1; i <= length($0); i++) {
			a = byte($0, i)
			if (a < 128) continue
			if (a >= 194 && a <= 223) c = 1
			else if (a >= 224 && a <= 239) c = 2
			else if (a >= 240 && a <= 244) c = 3
			else { bad = 1; continue }
			for (j = 0; j < c; j++) {
				b = byte($0, ++i)
				if (b < 128 || b > 191) bad = 1
			}
		}
	}
	END { exit bad ? 1 : 0 }
	' "$1"
}

if ! utf8_ok "$0"; then
	if command -v iconv >/dev/null 2>&1; then
		echo "[信息] 脚本不是 UTF-8 编码，正在自动转换为 UTF-8 后继续..."
		_self="$(mktemp /tmp/ouc-install.XXXXXX)" || exit 1
		if iconv -f GB18030 -t UTF-8 "$0" >"$_self" 2>/dev/null && utf8_ok "$_self"; then
			sh "$_self" "$@"
			_rc=$?
			rm -f "$_self"
			exit $_rc
		fi
		rm -f "$_self"
	fi
	echo "[错误] 脚本编码不是 UTF-8，且无法自动转换。" >&2
	echo "       请将脚本另存为 UTF-8 编码后重新上传（WinSCP 请用二进制传输模式）。" >&2
	exit 1
fi

# 去掉可能存在的 Windows 换行符，避免路由器上脚本无法执行
strip_cr() {
	for _f in "$@"; do
		[ -f "$_f" ] || continue
		tr -d '\015' <"$_f" >"$_f.crlf" 2>/dev/null && mv "$_f.crlf" "$_f"
	done
}

# ---------------- 卸载 ----------------
do_uninstall() {
	echo "=============================================="
	echo " 正在卸载 校园网自动登录 插件"
	echo "=============================================="
	# 兼容旧版服务名 ouc_autologin
	for _svc in ouc-net-autologin ouc_autologin; do
		/etc/init.d/$_svc stop >/dev/null 2>&1
		/etc/init.d/$_svc disable >/dev/null 2>&1
		rm -f /etc/init.d/$_svc
		rm -f /etc/rc.d/*$_svc
	done
	rm -f /usr/sbin/ouc-autologin
	rm -rf /usr/lib/ouc_autologin
	rm -f /usr/lib/lua/luci/controller/ouc_autologin.lua
	rm -rf /usr/lib/lua/luci/model/cbi/ouc_autologin
	rm -rf /usr/lib/lua/luci/view/ouc_autologin
	rm -rf /var/run/ouc_autologin
	rm -f /var/run/ouc-autologin.pid
	rm -rf /tmp/luci-indexcache /tmp/luci-modulecache
	/etc/init.d/uhttpd restart >/dev/null 2>&1
	echo ""
	echo "已卸载。配置文件 /etc/config/ouc_autologin 与日志 /var/log/ouc_autologin.log 已保留，"
	echo "如需彻底删除请执行： rm -f /etc/config/ouc_autologin /var/log/ouc_autologin.log"
	echo "=============================================="
	exit 0
}

[ "$1" = "uninstall" ] && do_uninstall

echo "=============================================="
echo " 中国海洋大学校园网自动登录 LuCI 插件 安装"
echo "=============================================="

# ---------------- 1. 环境检查 ----------------
echo "[1/6] 检查系统环境..."
for _t in uci ip awk sed tr; do
	command -v "$_t" >/dev/null 2>&1 || { echo "[错误] 缺少系统命令：$_t" >&2; exit 1; }
done

if ! command -v curl >/dev/null 2>&1; then
	if command -v apk >/dev/null 2>&1; then
		echo "      未检测到 curl，尝试通过 apk 安装..."
		apk update >/dev/null 2>&1
		apk add curl >/dev/null 2>&1
	elif command -v opkg >/dev/null 2>&1; then
		echo "      未检测到 curl，尝试通过 opkg 安装..."
		opkg update >/dev/null 2>&1
		opkg install curl >/dev/null 2>&1
	fi
fi
if ! command -v curl >/dev/null 2>&1; then
	echo "[警告] 仍未安装 curl，请手动安装："
	echo "       使用 opkg 的固件： opkg update && opkg install curl"
	echo "       使用 apk 的固件：  apk update && apk add curl"
fi

[ -d /usr/lib/lua/luci ] || echo "[警告] 未检测到 LuCI（/usr/lib/lua/luci），网页菜单可能无法显示。"

# ---------------- 2. 配置文件 ----------------
echo "[2/6] 写入配置文件..."
if [ ! -f /etc/config/ouc_autologin ]; then
cat > /etc/config/ouc_autologin <<'CONF_EOF'
config global 'global'
	option enabled '0'
	option boot_delay '30'
	option ssl_skip '0'
	option bind_target 'auto'
	option portal 'https://xha.ouc.edu.cn:802'
	option jsversion '4.1'
	option terminal_type '1'
	option login_method '1'
	option lang 'zh-cn'
	option retry_count '10'
	option retry_interval '5'
	option auto_enabled '1'
	option periodic_enabled '0'
	option periodic_interval '120'
	option mwan3_enabled '0'
	option mwan3_delay '50'
	option reboot_enabled '0'
	option reboot_cycle 'daily'
	option reboot_weekday '1'
	option reboot_day '1'
	option reboot_time '05:10'
CONF_EOF
	chmod 600 /etc/config/ouc_autologin
	echo "      已创建默认配置"
else
	echo "      已存在配置，保留原有设置（升级模式）"
fi

# ---------------- 版本文件（供 LuCI 显示与在线更新比对） ----------------
mkdir -p /usr/lib/ouc_autologin
printf '%s\n' "$OUC_VERSION_FULL" > /usr/lib/ouc_autologin/version
chmod 644 /usr/lib/ouc_autologin/version
printf '%s\n' "$OUC_UPDATE_URLS" > /usr/lib/ouc_autologin/update.urls
chmod 644 /usr/lib/ouc_autologin/update.urls
echo "      当前版本：$OUC_VERSION_FULL"

# ---------------- 3. 运行时脚本 ----------------
echo "[3/6] 写入登录守护进程..."
cat > /usr/sbin/ouc-autologin <<'RUNTIME_EOF'
#!/bin/sh
# 中国海洋大学校园网自动登录 - 运行时脚本
# 由 luci-app-ouc-autologin 安装与调用；请通过 LuCI 页面修改配置，不要直接编辑本文件。
# 配置：/etc/config/ouc_autologin
# 日志：/var/log/ouc_autologin.log（重启后自动清空）

PATH=/usr/sbin:/usr/bin:/sbin:/bin

# 关闭路径通配：账号分节名形如 @account[0]，其中的 [] 会被当成通配符
set -f

LOG_FILE=/var/log/ouc_autologin.log
RUN_DIR=/var/run/ouc_autologin
STATE_FILE=$RUN_DIR/state
LOCK_DIR=$RUN_DIR/login.lock

mkdir -p "$RUN_DIR"

log() {
	printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG_FILE" 2>/dev/null
	logger -t ouc-autologin "$*" 2>/dev/null
}

cfg() {
	uci -q get "ouc_autologin.$1" 2>/dev/null
}

cfgv() {
	_v="$(cfg "$1")"
	[ -n "$_v" ] || _v="$2"
	printf '%s' "$_v"
}

# 读取账号分节中的 option
# LuCI 保存的账号是匿名分节（uci show 显示为 @account[0]），
# 正确路径是 ouc_autologin.@account[0].xxx，不能写成 ouc_autologin.account.@account[0].xxx
acfg() {
	uci -q get "ouc_autologin.$1.$2" 2>/dev/null
}

acfgv() {
	_av="$(acfg "$1" "$2")"
	[ -n "$_av" ] || _av="$3"
	printf '%s' "$_av"
}

trim_log() {
	[ -f "$LOG_FILE" ] || return 0
	_size="$(wc -c <"$LOG_FILE" 2>/dev/null)"
	[ "${_size:-0}" -gt 262144 ] || return 0
	tail -c 131072 "$LOG_FILE" >"$LOG_FILE.tmp" 2>/dev/null && mv "$LOG_FILE.tmp" "$LOG_FILE"
}

# 把「逻辑接口名（wan/wan2）」或「网口名（eth0.2）」解析成实际网口
resolve_dev() {
	_name="$1"
	[ -n "$_name" ] || return 1
	if ip -4 addr show dev "$_name" >/dev/null 2>&1; then
		printf '%s' "$_name"
		return 0
	fi
	_dev=""
	if command -v jsonfilter >/dev/null 2>&1; then
		_dev="$(ubus call "network.interface.$_name" status 2>/dev/null | jsonfilter -e '@.l3_device' 2>/dev/null)"
	fi
	[ -n "$_dev" ] || _dev="$(uci -q get "network.$_name.device" 2>/dev/null)"
	[ -n "$_dev" ] || _dev="$(uci -q get "network.$_name.ifname" 2>/dev/null)"
	[ -n "$_dev" ] || return 1
	printf '%s' "$_dev"
}

get_ip() {
	ip -4 addr show dev "$1" 2>/dev/null | awk '$1 == "inet" { sub(/\/.*/, "", $2); print $2; exit }'
}

get_mac() {
	ip link show dev "$1" 2>/dev/null | awk '/link\/ether/ { print $2; exit }' | tr -d ':' | tr 'A-Z' 'a-z'
}

# 发起一次登录请求；$1 为 curl --interface 的目标（网口名或源 IP）
# 结果写入全局变量：_rc 退出码、_resp 响应体、_err stderr、_meta 对端/源 IP 与 HTTP 码
login_request() {
	_req_ip="$1"
	_req_f="$RUN_DIR/resp.$$"
	_req_e="$RUN_DIR/err.$$"
	_meta="$(curl $_ssl --interface "$_req_ip" --connect-timeout 8 --max-time 25 -s -S -G \
		"$_portal/eportal/portal/login" \
		--data-urlencode "callback=dr1003" \
		--data-urlencode "login_method=$(cfgv global.login_method 1)" \
		--data-urlencode "user_account=$_user" \
		--data-urlencode "user_password=$_pass" \
		--data-urlencode "wlan_user_ip=$_ip" \
		--data-urlencode "wlan_user_mac=$_mac" \
		--data-urlencode "jsVersion=$(cfgv global.jsversion 4.1)" \
		--data-urlencode "terminal_type=$(cfgv global.terminal_type 1)" \
		--data-urlencode "lang=$(cfgv global.lang zh-cn)" \
		--data-urlencode "v=$_rnd" \
		-o "$_req_f" -w '%{remote_ip} %{local_ip} %{http_code}' 2>"$_req_e")"
	_rc=$?
	_resp="$(cat "$_req_f" 2>/dev/null)"
	_err="$(cat "$_req_e" 2>/dev/null)"
	rm -f "$_req_f" "$_req_e"
}

# 登录单个账号，成功返回 0，失败返回 1，账号被禁用返回 3
login_account() {
	_sid="$1"

	[ "$(acfg "$_sid" enabled)" = "0" ] && return 3

	_user="$(acfg "$_sid" username)"
	_pass="$(acfg "$_sid" password)"
	_iface="$(acfg "$_sid" interface)"
	_mode="$(acfgv "$_sid" bind_mode iface)"

	if [ -z "$_user" ]; then
		log "[失败] 账号配置缺少学号/账号（$_sid）"
		return 1
	fi

	_dev=""
	_ip=""
	_mac=""

	case "$_mode" in
	custom)
		_ip="$(acfg "$_sid" custom_ip)"
		_mac="$(acfg "$_sid" custom_mac | tr -d ': ' | tr 'A-Z' 'a-z')"
		;;
	*)
		if [ -z "$_iface" ]; then
			log "[失败] 账号 $_user 未绑定接口"
			return 1
		fi
		_dev="$(resolve_dev "$_iface")"
		if [ -z "$_dev" ]; then
			log "[失败] 接口 $_iface 不存在或尚未就绪，跳过账号 $_user"
			return 1
		fi
		_ip="$(get_ip "$_dev")"
		case "$_mode" in
		iponly) _mac="" ;;
		zero)   _mac="0000000000" ;;
		*)      _mac="$(get_mac "$_dev")" ;;
		esac
		;;
	esac

	if [ -z "$_ip" ]; then
		log "[失败] 接口 ${_iface:-$_dev} 未获取到 IPv4 地址，无法登录 $_user"
		return 1
	fi

	_portal="$(cfgv global.portal https://xha.ouc.edu.cn:802)"
	_ssl=""
	[ "$(cfgv global.ssl_skip 0)" = "1" ] && _ssl="-k"

	_rnd="$(awk -v s="$(date +%s)$$" 'BEGIN { srand(s); printf "%d", int(rand() * 9000) + 1000 }')"

	# 决定 curl 的 --interface 参数：网口名（强制从该网口出包）或源 IP
	# custom 模式没有真实网口，只能用自定义 IP
	_bind="$_ip"
	_bind_desc="源 IP $_ip"
	case "$_mode" in
	custom) ;;
	*)
		case "$(cfgv global.bind_target auto)" in
		ip)     ;;
		device) _bind="$_dev"; _bind_desc="网口 $_dev" ;;
		*)
			if [ -n "$_dev" ]; then
				_bind="$_dev"
				_bind_desc="网口 $_dev"
			fi
			;;
		esac
		;;
	esac

	log "[登录] 接口 ${_dev:-自定义} ($_ip) MAC ${_mac:--} 账号 $_user"

	login_request "$_bind"

	# curl 45 = 网口绑定失败（固件 curl 不支持 SO_BINDTODEVICE 等），自动退回源 IP 重试
	if [ "$_rc" -eq 45 ] && [ "$_bind" != "$_ip" ]; then
		log "[提示] $_user 按网口名 $_bind 绑定失败，改用源 IP $_ip 重试"
		_bind="$_ip"
		_bind_desc="源 IP $_ip"
		login_request "$_bind"
	fi

	# 诊断信息：绑定方式、实际连接的对端 IP、本地源 IP、HTTP 状态码
	# 若对端 IP 与其它接口不同或 HTTP 非 200，可判断是网段/节点问题而非账号问题
	set -- $_meta
	log "[诊断] $_user 绑定${_bind_desc} 连接 ${1:--}（源 ${2:--}）HTTP ${3:--}"

	if [ "$_rc" -ne 0 ]; then
		log "[失败] $_user 登录请求出错（curl 返回 $_rc）：${_err:-$_resp}"
		return 1
	fi

	case "$_resp" in
	*'"result":"1"'*|*'"result":1'*|*'ret_code":2'*|*'认证成功'*|*'登录成功'*)
		log "[成功] $_user：$_resp"
		return 0
		;;
	esac

	log "[返回] $_user：${_resp:-（空响应）}"
	return 1
}

# $1 = 执行轮数（默认 2 轮）；每轮都会对所有启用账号完整登录一次
run_all() {
	_rounds="$1"
	case "$_rounds" in ''|*[!0-9]*|0) _rounds=2 ;; esac

	_ids="$(uci -q show ouc_autologin 2>/dev/null | sed -n 's/^ouc_autologin\.\([^.=]*\)=account$/\1/p')"

	_total=0
	for _sid in $_ids; do
		[ "$(acfg "$_sid" enabled)" = "0" ] && continue
		_total=$((_total + 1))
	done

	if [ "$_total" -eq 0 ]; then
		log "[提示] 没有启用中的账号，跳过本轮登录"
		return 0
	fi

	login_round() {
		_okcnt=0
		_first=1
		log "===== $1 登录开始（启用账号 $_total 个）====="
		for _sid in $_ids; do
			[ "$(acfg "$_sid" enabled)" = "0" ] && continue
			# 接口之间间隔 3 秒，避免多个接口同时向认证服务器发起请求
			if [ "$_first" = "1" ]; then
				_first=0
			else
				sleep 3
			fi
			login_account "$_sid" && _okcnt=$((_okcnt + 1))
		done
	}

	# 注意：本函数里不能复用 daemon_main 的变量名（如 _n），
	# shell 没有局部变量，会上层调用方的循环计数器被改写
	_rn=0
	while [ "$_rn" -lt "$_rounds" ]; do
		_rn=$((_rn + 1))
		[ "$_rn" -gt 1 ] && sleep 5
		login_round "第$_rn轮"
	done

	log "===== 登录流程结束：成功 $_okcnt/$_total ====="
	printf '%s 成功 %s/%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$_okcnt" "$_total" >"$STATE_FILE" 2>/dev/null
	[ "$_okcnt" -gt 0 ]
}

# $1 = 执行轮数，默认 2 轮
login_all() {
	_login_rounds="$1"
	case "$_login_rounds" in ''|*[!0-9]*|0) _login_rounds=2 ;; esac

	# 总开关：未启用插件时不做任何登录，也不写日志
	[ "$(cfgv global.enabled 0)" = "1" ] || return 1

	trim_log
	if ! mkdir "$LOCK_DIR" 2>/dev/null; then
		_lpid="$(cat "$LOCK_DIR/pid" 2>/dev/null)"
		if [ -n "$_lpid" ] && [ -d "/proc/$_lpid" ]; then
			log "[跳过] 已有登录任务正在执行"
			return 1
		fi
		rm -rf "$LOCK_DIR"
		mkdir "$LOCK_DIR" 2>/dev/null || return 1
	fi
	echo $$ >"$LOCK_DIR/pid"

	run_all "$_login_rounds"
	_rc=$?
	rm -rf "$LOCK_DIR"
	return $_rc
}

daemon_main() {
	if [ "$(cfgv global.enabled 0)" != "1" ]; then
		return 0
	fi

	_delay="$(cfgv global.boot_delay 30)"
	case "$_delay" in ''|*[!0-9]*) _delay=30 ;; esac
	log "守护进程已启动，等待 ${_delay} 秒后开始自动登录"
	sleep "$_delay"

	# 可选：开机延迟重启 mwan3（规避部分固件的负载均衡时序问题）
	if [ "$(cfgv global.mwan3_enabled 0)" = "1" ]; then
		_mw="$(cfgv global.mwan3_delay 50)"
		case "$_mw" in ''|*[!0-9]*) _mw=50 ;; esac
		(
			sleep "$_mw"
			log "开机 ${_mw} 秒后重启 mwan3 服务"
			mwan3 restart >/dev/null 2>&1 || log "重启 mwan3 失败（是否未安装 mwan3？）"
		) &
	fi

	_retries="$(cfgv global.retry_count 10)"
	case "$_retries" in ''|*[!0-9]*|0) _retries=10 ;; esac
	_intv="$(cfgv global.retry_interval 5)"
	case "$_intv" in ''|*[!0-9]*) _intv=5 ;; esac

	if [ "$(cfgv global.auto_enabled 1)" = "1" ]; then
		_n=0
		while [ "$_n" -lt "$_retries" ]; do
			_n=$((_n + 1))
			log "开机自动登录（第 $_n/$_retries 次尝试）"
			# 固定执行满设定次数，不再因某个账号成功而提前停止
			login_all 2
			[ "$_n" -lt "$_retries" ] && sleep "$_intv"
		done
	else
		log "自动登录已关闭，跳过开机登录"
	fi

	_tick=10
	_periodic_timer=0
	_reboot_stamp=""

	while :; do
		sleep "$_tick"

		# 运行时总开关：插件被停用后不执行任何操作
		if [ "$(cfgv global.enabled 0)" != "1" ]; then
			continue
		fi

		# 定时重启（每天 / 每周 / 每月）
		if [ "$(cfgv global.reboot_enabled 0)" = "1" ]; then
			_rtime="$(cfgv global.reboot_time 05:10)"
			_rtarget="$(printf '%s' "$_rtime" | awk -F: '{ h = $1 + 0; m = (NF > 1) ? $2 + 0 : 0; if (h > 23) h = 23; if (m > 59) m = 59; printf "%d", h * 60 + m }')"
			_rnow="$(date +%H:%M | awk -F: '{ printf "%d", $1 * 60 + $2 }')"
			_today="$(date +%Y-%m-%d)"
			_cycle="$(cfgv global.reboot_cycle daily)"
			_rdayok=1
			case "$_cycle" in
			weekly)
				[ "$(date +%w)" = "$(cfgv global.reboot_weekday 1)" ] || _rdayok=0
				;;
			monthly)
				[ "$(date +%d | sed 's/^0//')" = "$(cfgv global.reboot_day 1 | sed 's/^0*//')" ] || _rdayok=0
				;;
			esac
			if [ "$_rdayok" = "1" ] && [ "$_rnow" = "$_rtarget" ] && [ "$_reboot_stamp" != "$_today" ]; then
				_reboot_stamp="$_today"
				log "到达定时重启时间 $_rtime（周期：$_cycle），正在重启路由器"
				sync
				reboot
			fi
		fi

		# 定时登录（可选，受「自动登录」总开关控制）
		if [ "$(cfgv global.auto_enabled 1)" = "1" ] && [ "$(cfgv global.periodic_enabled 0)" = "1" ]; then
			_pi="$(cfgv global.periodic_interval 120)"
			case "$_pi" in ''|*[!0-9]*|0) _pi=120 ;; esac
			_periodic_timer=$((_periodic_timer + _tick))
			if [ "$_periodic_timer" -ge $((_pi * 60)) ]; then
				_periodic_timer=0
				log "到达定时登录时间（间隔 $_pi 分钟）"
				# 定时登录执行 1 次（1 次 = 两轮）
				login_all 2
			fi
		fi
	done
}

case "$1" in
	daemon) daemon_main ;;
	*)      login_all 2 ;;
esac
RUNTIME_EOF

# ---------------- 4. 开机自启 ----------------
echo "[4/6] 写入开机启动服务..."
# 清理旧版服务名 ouc_autologin，避免启动项列表里出现两个条目
if [ -f /etc/init.d/ouc_autologin ]; then
	/etc/init.d/ouc_autologin stop >/dev/null 2>&1
	/etc/init.d/ouc_autologin disable >/dev/null 2>&1
	rm -f /etc/init.d/ouc_autologin
	rm -f /etc/rc.d/*ouc_autologin
	echo "      已清理旧版启动项 ouc_autologin"
fi

cat > /etc/init.d/ouc-net-autologin <<'INIT_EOF'
#!/bin/sh /etc/rc.common
# 中国海洋大学校园网自动登录 守护进程

START=99
STOP=10
USE_PROCD=1

PROG=/usr/sbin/ouc-autologin

start_service() {
	[ "$(uci -q get ouc_autologin.global.enabled)" = "1" ] || return 0

	procd_open_instance
	procd_set_param command "$PROG" daemon
	procd_set_param respawn 3600 5 5
	procd_set_param pidfile /var/run/ouc-autologin.pid
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}

reload_service() {
	stop
	start
}
INIT_EOF

# ---------------- 5. LuCI 页面 ----------------
echo "[5/6] 写入 LuCI 页面..."
mkdir -p /usr/lib/lua/luci/controller
mkdir -p /usr/lib/lua/luci/model/cbi/ouc_autologin
mkdir -p /usr/lib/lua/luci/view/ouc_autologin

cat > /usr/lib/lua/luci/controller/ouc_autologin.lua <<'CTRL_EOF'
module("luci.controller.ouc_autologin", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/ouc_autologin") then
		return
	end

	local page = entry({"admin", "network", "ouc_autologin"},
		alias("admin", "network", "ouc_autologin", "basic"),
		_("OUC-NetLogin"), 60)
	page.dependent = false

	entry({"admin", "network", "ouc_autologin", "basic"},
		cbi("ouc_autologin/basic"), _("基本设置"), 10).leaf = true
	entry({"admin", "network", "ouc_autologin", "auto"},
		cbi("ouc_autologin/auto"), _("自动登录与掉线检测"), 20).leaf = true
	entry({"admin", "network", "ouc_autologin", "log"},
		template("ouc_autologin/log"), _("登录日志"), 30).leaf = true
	entry({"admin", "network", "ouc_autologin", "update"},
		template("ouc_autologin/update"), _("检查更新"), 40).leaf = true

	entry({"admin", "network", "ouc_autologin", "logdata"},
		call("action_logdata")).leaf = true
	entry({"admin", "network", "ouc_autologin", "run"},
		call("action_run")).leaf = true
	entry({"admin", "network", "ouc_autologin", "clearlog"},
		call("action_clearlog")).leaf = true
	entry({"admin", "network", "ouc_autologin", "status"},
		call("action_status")).leaf = true
	entry({"admin", "network", "ouc_autologin", "version"},
		call("action_version")).leaf = true
	entry({"admin", "network", "ouc_autologin", "checkupdate"},
		call("action_checkupdate")).leaf = true
	entry({"admin", "network", "ouc_autologin", "doupdate"},
		call("action_doupdate")).leaf = true
	entry({"admin", "network", "ouc_autologin", "updatestatus"},
		call("action_updatestatus")).leaf = true
end

local function read_text(path, maxlen)
	local fs = require "nixio.fs"
	if not fs.access(path) then
		return ""
	end
	local data = fs.readfile(path) or ""
	if maxlen and #data > maxlen then
		data = string.sub(data, -maxlen)
	end
	return data
end

function action_logdata()
	luci.http.prepare_content("text/plain; charset=utf-8")
	if require("luci.model.uci").cursor():get("ouc_autologin", "global", "enabled") ~= "1" then
		luci.http.write("")
		return
	end
	luci.http.write(read_text("/var/log/ouc_autologin.log", 204800))
end

function action_run()
	luci.http.prepare_content("text/plain; charset=utf-8")
	if require("luci.model.uci").cursor():get("ouc_autologin", "global", "enabled") ~= "1" then
		luci.http.write("插件未启用：请在「基本设置 - 全局配置」勾选「启用插件」并保存应用后再使用。")
		return
	end
	luci.sys.exec("(/usr/sbin/ouc-autologin once >/dev/null 2>&1) &")
	luci.http.write("已触发手动登录，请稍后查看日志")
end

function action_clearlog()
	luci.sys.exec("rm -f /var/log/ouc_autologin.log")
	luci.http.prepare_content("text/plain; charset=utf-8")
	luci.http.write("日志已清空")
end

function action_status()
	local fs = require "nixio.fs"

	if require("luci.model.uci").cursor():get("ouc_autologin", "global", "enabled") ~= "1" then
		luci.http.prepare_content("text/plain; charset=utf-8")
		luci.http.write("○ 插件未启用：自动登录、手动登录等全部功能均已停用")
		return
	end

	local running = false

	local pid = read_text("/var/run/ouc-autologin.pid"):match("(%d+)")
	if pid and fs.access("/proc/" .. pid) then
		running = true
	elseif luci.sys.call("pgrep -f '/usr/sbin/ouc-autologin' >/dev/null 2>&1") == 0 then
		running = true
	end

	local state = read_text("/var/run/ouc_autologin/state"):gsub("%s+$", "")
	local text = running and "● 服务运行中" or "○ 服务未运行（请检查插件是否启用）"
	if state ~= "" then
		text = text .. "　｜　最近登录：" .. state
	end

	luci.http.prepare_content("text/plain; charset=utf-8")
	luci.http.write(text)
end

------------------------------------------------------------------
-- 在线更新
------------------------------------------------------------------
-- 更新源由安装脚本写入 /usr/lib/ouc_autologin/update.urls，按顺序尝试
local URL_FILE = "/usr/lib/ouc_autologin/update.urls"
local VERSION_FILE = "/usr/lib/ouc_autologin/version"
local UPDATE_STATUS = "/var/run/ouc_autologin/update.status"

local function read_lines(path)
	local fs = require "nixio.fs"
	local out = {}
	if not fs.access(path) then
		return out
	end
	local data = fs.readfile(path) or ""
	for line in data:gmatch("[^\r\n]+") do
		out[#out + 1] = line
	end
	return out
end

-- 返回本机完整版本号（含时间戳，如 1.1.0.202612042150）
local function local_version()
	local l = read_lines(VERSION_FILE)
	return l[1] or "0.0.0"
end

-- 远端完整版本号同样为 版本号 + 修改时间数字
local function parse_remote_version(text)
	local base = text:match('OUC_VERSION="([^"]+)"')
	if not base then
		return nil
	end
	local date = text:match('OUC_RELEASE_DATE="([^"]+)"') or ""
	return base .. "." .. date:gsub("%D", "")
end

-- 逐段数字比较，返回 -1 / 0 / 1
local function ver_cmp(a, b)
	local pa, pb = {}, {}
	for n in tostring(a):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
	for n in tostring(b):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
	for i = 1, math.max(#pa, #pb) do
		local x, y = pa[i] or 0, pb[i] or 0
		if x ~= y then
			return x < y and -1 or 1
		end
	end
	return 0
end

local function http_get(url, out)
	local cmd
	if luci.sys.call("command -v curl >/dev/null 2>&1") == 0 then
		cmd = string.format("curl -fsSL --connect-timeout 5 -m 10 -o '%s' '%s'", out, url)
	else
		cmd = string.format("wget -q -O '%s' -T 10 '%s'", out, url)
	end
	return luci.sys.call(cmd .. " >/dev/null 2>&1")
end

local function fetch_remote_version()
	local fs = require "nixio.fs"
	local tmp = "/tmp/ouc-remote-version"
	-- 多源依次尝试，总耗时上限 30 秒，避免网页请求被 uhttpd 超时切断
	local deadline = os.time() + 30
	for _, url in ipairs(read_lines(URL_FILE)) do
		if os.time() > deadline then
			break
		end
		fs.remove(tmp)
		if http_get(url, tmp) == 0 and fs.access(tmp) then
			local data = fs.readfile(tmp) or ""
			fs.remove(tmp)
			if #data > 1024 then
				local full = parse_remote_version(data)
				if full then
					return full
				end
			end
		end
	end
	fs.remove(tmp)
	return nil
end

function action_version()
	luci.http.prepare_content("text/plain; charset=utf-8")
	luci.http.write("VERSION|" .. local_version())
end

function action_checkupdate()
	luci.http.prepare_content("text/plain; charset=utf-8")
	local cur = local_version()
	local remote = fetch_remote_version()
	if not remote then
		luci.http.write("ERROR|无法连接更新服务器，请确认路由器已联网（校园网未登录时无法检查更新）")
		return
	end
	if ver_cmp(remote, cur) > 0 then
		luci.http.write("NEW|" .. remote .. "|" .. cur)
	else
		luci.http.write("LATEST|" .. cur)
	end
end

function action_doupdate()
	luci.http.prepare_content("text/plain; charset=utf-8")
	local fs = require "nixio.fs"
	if fs.access(UPDATE_STATUS) then
		local state = (fs.readfile(UPDATE_STATUS) or ""):match("^([^|]*)")
		if state == "running" then
			luci.http.write("BUSY|已有更新任务正在进行中，请稍候")
			return
		end
	end
	fs.remove(UPDATE_STATUS)
	luci.sys.call("mkdir -p /var/run/ouc_autologin")
	if not fs.access("/usr/lib/ouc_autologin/selfupdate.sh") then
		luci.http.write("ERROR|未找到更新脚本，请重新运行安装脚本")
		return
	end
	-- 后台执行：安装过程中 uhttpd 会重启，不能同步等待
	if luci.sys.call("command -v start-stop-daemon >/dev/null 2>&1") == 0 then
		luci.sys.call("start-stop-daemon -S -b -x /usr/lib/ouc_autologin/selfupdate.sh")
	else
		luci.sys.call("nohup /usr/lib/ouc_autologin/selfupdate.sh >/tmp/ouc-update.log 2>&1 &")
	end
	luci.http.write("STARTED|已开始更新，正在下载新版本 ...，等待1-2分钟后请刷新本页面查看更新状态")
end

function action_updatestatus()
	luci.http.prepare_content("text/plain; charset=utf-8")
	local fs = require "nixio.fs"
	if not fs.access(UPDATE_STATUS) then
		luci.http.write("NONE|")
		return
	end
	luci.http.write((fs.readfile(UPDATE_STATUS) or ""):gsub("%s+$", ""))
end
CTRL_EOF

cat > /usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua <<'BASIC_EOF'
local uci = require "luci.model.uci".cursor()

-- 只列出「网络 - 接口」中已创建的逻辑接口（wan、wan2 等），不列物理网口
local function iface_list()
	local list, seen = {}, {}

	local function add(name, dev)
		if name and name ~= "" and name ~= "loopback"
			and name:match("^[%w%._%-]+$") and not seen[name] then
			seen[name] = true
			list[#list + 1] = { name = name, dev = dev }
		end
	end

	uci:foreach("network", "interface", function(sec)
		local name = sec[".name"]
		if name ~= "loopback" and name ~= "lan" then
			add(name, sec.device or sec.ifname)
		end
	end)

	-- 保留账号中已保存、但当前接口列表里不存在的旧值，避免下拉框显示为空
	uci:foreach("ouc_autologin", "account", function(sec)
		add(sec.interface, nil)
	end)

	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

m = Map("ouc_autologin", translate("中国海洋大学校园网自动登录(OUC-NetLogin)"),
	translate("多个校园网账号可分别绑定不同接口同时在线，进行单线多拨/多线多拨，从而实现多 WAN 聚合叠加带宽。"))

s = m:section(SimpleSection)
s.template = "ouc_autologin/intro"

s = m:section(NamedSection, "global", "global", translate("全局配置"))
s.anonymous = true
s.addremove = false

o = s:option(Flag, "enabled", translate("启用插件"))
o.rmempty = false
o.default = "0"
o.description = translate("总开关：不勾选时，自动登录、手动登录等全部功能均不可用。")

o = s:option(Value, "boot_delay", translate("开机启动延时"),
	translate("系统启动后等待网络接口就绪的时间（秒），建议 30 秒以上。"))
o.datatype = "uinteger"
o.default = "30"

o = s:option(Flag, "ssl_skip", translate("跳过 SSL 证书验证"),
	translate("遇到 SSL 证书方面的报错时，勾选「跳过 SSL 证书验证」，对应 curl 的 -k 参数，用于忽略证书校验错误（如听海苑等区域需要）。"))
o.rmempty = false
o.default = "0"

o = s:option(ListValue, "bind_target", translate("登录出接口方式"),
	translate("自动：优先按网口名绑定（强制从该网口出包，可避免 mwan3 把包送错口），网口绑定失败时自动改用源 IP。"))
o.default = "auto"
o:value("auto", translate("自动（推荐）"))
o:value("device", translate("仅按网口名绑定"))
o:value("ip", translate("仅按源 IP 绑定"))

s = m:section(TypedSection, "account", translate("账号列表"),
	translate("每个接口绑定一个校园网端口。绑定模式为「自定义 IP / MAC」时需额外填写右侧两列。"))
s.anonymous = true
s.addremove = true
s.template = "cbi/tblsection"

o = s:option(Flag, "enabled", translate("启用"))
o.rmempty = false
o.default = "1"
o.width = "8%"

o = s:option(Value, "interface", translate("绑定接口"))
o.width = "17%"
o:value("", translate("-- 请选择 --"))
for _, item in ipairs(iface_list()) do
	if item.dev and item.dev ~= "" then
		o:value(item.name, item.name .. "（" .. item.dev .. "）")
	else
		o:value(item.name, item.name)
	end
end

o = s:option(Value, "username", translate("学号/账号"))
o.width = "17%"
o.rmempty = false

o = s:option(Value, "password", translate("密码"))
o.width = "17%"
o.password = true
o.rmempty = true

o = s:option(ListValue, "bind_mode", translate("绑定模式"))
o.width = "20%"
o.default = "iface"
o:value("iface", translate("接口 IP + 接口 MAC（推荐）"))
o:value("iponly", translate("接口 IP，MAC 留空"))
o:value("zero", translate("接口 IP，MAC 填 0"))
o:value("custom", translate("自定义 IP / MAC"))

o = s:option(Value, "custom_ip", translate("自定义 IP"))
o.width = "10%"
o.datatype = "ip4addr"
o.placeholder = translate("一般无需填写")
o:depends("bind_mode", "custom")

o = s:option(Value, "custom_mac", translate("自定义 MAC"))
o.width = "11%"
o.placeholder = translate("一般无需填写")
o:depends("bind_mode", "custom")

function m.on_after_commit(self)
	if self.uci:get("ouc_autologin", "global", "enabled") == "1" then
		luci.sys.call("/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1")
	else
		-- 插件未启用时彻底停用：停止守护进程并清空日志与状态
		luci.sys.call("/etc/init.d/ouc-net-autologin stop >/dev/null 2>&1")
		luci.sys.call("rm -f /var/log/ouc_autologin.log; rm -rf /var/run/ouc_autologin /var/run/ouc-autologin.pid")
	end
end

return m
BASIC_EOF

cat > /usr/lib/lua/luci/view/ouc_autologin/intro.htm <<'INTRO_EOF'
<%
local enabled = (require("luci.model.uci").cursor():get("ouc_autologin", "global", "enabled") or "0") == "1"
local run_url = luci.dispatcher.build_url("admin", "network", "ouc_autologin", "run")

local cur_ver = "0.0.0"
local _ok, _fs = pcall(require, "nixio.fs")
if _ok and _fs.access("/usr/lib/ouc_autologin/version") then
	for _l in ((_fs.readfile("/usr/lib/ouc_autologin/version") or ""):gmatch("[^\r\n]+")) do
		cur_ver = _l
		break
	end
end
%>
<div class="cbi-section">
	<h3><%:说明%></h3>
	<div class="cbi-section-node">
		<div style="line-height:1.9">
			<b><%:1. 本插件支持中国海洋大学校园网多接口、多账号同时登录。%></b><br />
			<b><%:2. 主要为%><span style="color:#e53935;font-weight:bold"><%:【西海岸校区】%></span><%:设计，%><span style="color:#2e7d32;font-weight:bold"><%:【崂山校区】%></span><%:可用 PPPoE 拨号登录，无需使用本插件；%><span style="color:#1565c0;font-weight:bold"><%:【浮山/鱼山校区】%></span><%:未测试。%></b><br />
			<b><%:3. 建议在多 WAN 环境下为每个接口都填写校园网账号及密码，以实现多 WAN 聚合带宽叠加。%></b><br />
			<b><%:4. 校园网使用时请关闭「网络 - DHCP/DNS - 重绑定保护」。%></b><br />
			<b><%:5. 校园网相关网址（点击直接打开）：%></b><br />
			<span style="color:#888">
				<a href="https://xha.ouc.edu.cn" target="_blank" rel="noopener noreferrer"><%:西海岸校区上网登录页%></a>
				（xha.ouc.edu.cn）　·　
				<a href="https://wljf.ouc.edu.cn" target="_blank" rel="noopener noreferrer"><%:校园网用户自助服务系统%></a>
				（wljf.ouc.edu.cn）
			</span><br />
			<b><%:------------------------------------------------------------ %></b><br />
			<span style="color:#888"><%:版本%>：v<%=cur_ver%>　·　<%:项目地址%>：<a href="https://github.com/jiange6666/OUC_Network" target="_blank" rel="noopener noreferrer">https://github.com/jiange6666/OUC_Network</a></span>
		</div>
	</div>
</div>

<div class="cbi-section">
	<h3><%:手动登录%></h3>
	<div class="cbi-section-node">
		<p>
			<button type="button" class="cbi-button cbi-button-apply" id="btn-login"
				<% if not enabled then %>disabled="disabled"<% end %>><%:立即登录%></button>
			<span id="login-msg" style="margin-left:10px;color:#666"></span>
		</p>
		<% if not enabled then %>
		<p style="color:#c00;font-weight:bold"><%:插件未启用：自动登录、手动登录等全部功能均已停用。请先勾选「启用插件」并保存应用。%></p>
		<% end %>
		<p class="cbi-section-descr"><%:立即登录会按下方账号列表执行一轮登录，结果可在「登录日志」标签页查看。%></p>
	</div>
</div>

<script type="text/javascript">
(function () {
	var btn = document.getElementById('btn-login');
	var msg = document.getElementById('login-msg');
	if (!btn || btn.disabled) return;

	btn.onclick = function () {
		btn.disabled = true;
		msg.style.color = '#666';
		msg.textContent = '<%:正在执行...%>';
		var xhr = new XMLHttpRequest();
		xhr.open('GET', '<%=run_url%>?t=' + new Date().getTime(), true);
		xhr.onreadystatechange = function () {
			if (xhr.readyState !== 4) return;
			if (xhr.status === 200) {
				msg.textContent = xhr.responseText;
				msg.style.color = xhr.responseText.indexOf('未启用') >= 0 ? '#c00' : '#2a7';
			} else {
				msg.textContent = '<%:请求失败，请刷新页面重试。%>';
				msg.style.color = '#c00';
			}
			btn.disabled = false;
		};
		xhr.send(null);
	};
})();
</script>
INTRO_EOF

cat > /usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua <<'AUTO_EOF'
m = Map("ouc_autologin", translate("自动登录与掉线检测"),
	translate("配置登录重试、定时登录、定时重启等策略。"))

s = m:section(NamedSection, "global", "global", translate("自动登录"))
s.anonymous = true
s.addremove = false

o = s:option(Flag, "auto_enabled", translate("自动登录"))
o.rmempty = false
o.default = "1"
o.description = translate("总开关：勾选后开机自动登录与定时登录才会执行；不勾选时仅可手动点击「立即登录」。")

o = s:option(Value, "retry_count", translate("开机登录尝试次数"),
	translate("开机后连续尝试登录的次数，全部失败才停止。"))
o.datatype = "uinteger"
o.default = "10"
o:depends("auto_enabled", "1")

o = s:option(Value, "retry_interval", translate("每次尝试间隔（秒）"))
o.datatype = "uinteger"
o.default = "5"
o:depends("auto_enabled", "1")

o = s:option(Flag, "periodic_enabled", translate("启用定时登录"),
	translate("按固定间隔重新执行一次登录，部分场景下可作为兜底。"))
o.rmempty = false
o.default = "0"
o:depends("auto_enabled", "1")

o = s:option(Value, "periodic_interval", translate("定时登录间隔（分钟）"),
	translate("例如 120 表示每 2 小时执行一次登录脚本，不建议设置过小。"))
o.datatype = "uinteger"
o.default = "120"
o:depends({ auto_enabled = "1", periodic_enabled = "1" })

o = s:option(Flag, "mwan3_enabled", translate("开机重启 mwan3 服务"),
	translate("正常无需开启，个别时候部分固件开机时 mwan3 时序有问题，延迟重启一次可恢复正常负载均衡。"))
o.rmempty = false
o.default = "0"

o = s:option(Value, "mwan3_delay", translate("重启延时"),
	translate("开机后等待多少秒再重启 mwan3，默认 50 秒。"))
o.datatype = "uinteger"
o.default = "50"
o.placeholder = translate("50（秒）")
o:depends("mwan3_enabled", "1")

o = s:option(Flag, "reboot_enabled", translate("定时重启路由器"),
	translate("勾选后默认每天 05:10 重启；重启后会自动重新登录。"))
o.rmempty = false
o.default = "0"

o = s:option(ListValue, "reboot_cycle", translate("重启周期"))
o.default = "daily"
o:value("daily", translate("每天"))
o:value("weekly", translate("每周"))
o:value("monthly", translate("每月"))
o:depends("reboot_enabled", "1")

o = s:option(ListValue, "reboot_weekday", translate("星期"))
o.default = "1"
o:value("0", translate("周日"))
o:value("1", translate("周一"))
o:value("2", translate("周二"))
o:value("3", translate("周三"))
o:value("4", translate("周四"))
o:value("5", translate("周五"))
o:value("6", translate("周六"))
o:depends({ reboot_enabled = "1", reboot_cycle = "weekly" })

o = s:option(Value, "reboot_day", translate("每月几号"))
o.datatype = "range(1,28)"
o.default = "1"
o.placeholder = translate("1-28")
o:depends({ reboot_enabled = "1", reboot_cycle = "monthly" })

o = s:option(Value, "reboot_time", translate("重启时间"),
	translate("24 小时制，格式为 时:分，默认 05:10。请尽量避开整点，避免大量设备同时登录。"))
o.default = "05:10"
o.placeholder = translate("05:10")
o:depends("reboot_enabled", "1")

s = m:section(NamedSection, "global", "global", translate("掉线检测"))
s.anonymous = true
s.addremove = false

o = s:option(DummyValue, "_detect_notice", translate("功能状态"))
o.rawhtml = true
o.cfgvalue = function()
	return translate("暂不开放使用。")
end

s = m:section(NamedSection, "global", "global", translate("登录参数"),
	translate("以下参数与认证服务器匹配，保持默认即可，不可修改。"))
s.anonymous = true
s.addremove = false

o = s:option(Value, "portal", translate("认证服务器地址"))
o.default = "https://xha.ouc.edu.cn:802"
o.rmempty = false
o.readonly = true

o = s:option(Value, "jsversion", translate("jsVersion"))
o.default = "4.1"
o.rmempty = false
o.readonly = true

o = s:option(Value, "terminal_type", translate("terminal_type"))
o.default = "1"
o.rmempty = false
o.readonly = true

o = s:option(Value, "login_method", translate("login_method"))
o.default = "1"
o.rmempty = false
o.readonly = true

o = s:option(Value, "lang", translate("lang"))
o.default = "zh-cn"
o.rmempty = false
o.readonly = true

function m.on_after_commit(self)
	if self.uci:get("ouc_autologin", "global", "enabled") == "1" then
		luci.sys.call("/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1")
	else
		luci.sys.call("/etc/init.d/ouc-net-autologin stop >/dev/null 2>&1")
	end
end

return m
AUTO_EOF

cat > /usr/lib/lua/luci/view/ouc_autologin/log.htm <<'VIEW_EOF'
<%+header%>

<h2 name="content"><%:登录日志%></h2>

<%
local log_enabled = (require("luci.model.uci").cursor():get("ouc_autologin", "global", "enabled") or "0") == "1"
%>
<% if not log_enabled then %>
<div class="cbi-section">
	<p style="color:#c00;font-weight:bold"><%:插件未启用：自动登录、手动登录等全部功能均已停用，日志已在停用时清空。%></p>
</div>
<% end %>

<div class="cbi-section">
	<h3><%:操作%></h3>
	<div class="cbi-section-node">
		<p>
			<button class="cbi-button cbi-button-reset" id="btn-clear"><%:清空日志%></button>
			<button class="cbi-button cbi-button-action" id="btn-refresh"><%:刷新%></button>
		</p>
		<p id="status" style="color:#555"><%:正在获取状态...%></p>
		<pre id="logbox" style="max-height:60vh;overflow:auto;background:#f7f7f7;border:1px solid #ddd;border-radius:3px;padding:10px;font-size:12px;line-height:1.5;white-space:pre-wrap;word-break:break-all"><%:加载中...%></pre>
		<p class="cbi-section-descr"><%:日志保存在 /var/log/ouc_autologin.log，路由器重启后自动清空；同时会写入系统日志（logger 标签 ouc-autologin）。%></p>
	</div>
</div>

<script type="text/javascript">
(function () {
	var urls = {
		log: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "logdata")%>',
		clear: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "clearlog")%>',
		status: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "status")%>'
	};

	function el(id) { return document.getElementById(id); }

	function get(url, cb) {
		var xhr = new XMLHttpRequest();
		xhr.open('GET', url + '?t=' + new Date().getTime(), true);
		xhr.onreadystatechange = function () {
			if (xhr.readyState === 4 && xhr.status === 200 && cb) cb(xhr.responseText);
		};
		xhr.send(null);
	}

	function refreshLog() {
		get(urls.log, function (text) {
			var box = el('logbox');
			var stick = (box.scrollTop + box.clientHeight >= box.scrollHeight - 30);
			box.textContent = text || '';
			if (stick) box.scrollTop = box.scrollHeight;
		});
	}

	function refreshStatus() {
		get(urls.status, function (text) { el('status').textContent = text; });
	}

	el('btn-refresh').onclick = function () { refreshLog(); refreshStatus(); };

	el('btn-clear').onclick = function () {
		if (!confirm('<%:确定清空登录日志？%>')) return;
		get(urls.clear, function () { refreshLog(); });
	};

	refreshLog();
	refreshStatus();
	setInterval(refreshLog, 5000);
	setInterval(refreshStatus, 10000);
})();
</script>

<%+footer%>
VIEW_EOF

cat > /usr/lib/lua/luci/view/ouc_autologin/update.htm <<'UPDATEVIEW_EOF'
<%+header%>

<h2 name="content"><%:检查更新%></h2>

<%
local cur_ver = "0.0.0"
local url_list = {}
local _ok, _fs = pcall(require, "nixio.fs")
if _ok and _fs.access("/usr/lib/ouc_autologin/version") then
	for _l in ((_fs.readfile("/usr/lib/ouc_autologin/version") or ""):gmatch("[^\r\n]+")) do
		cur_ver = _l
		break
	end
end
if _ok and _fs.access("/usr/lib/ouc_autologin/update.urls") then
	for _u in ((_fs.readfile("/usr/lib/ouc_autologin/update.urls") or ""):gmatch("[^\r\n]+")) do
		if _u ~= "" then
			url_list[#url_list + 1] = _u
		end
	end
end
%>

<div class="cbi-section">
	<h3><%:版本信息%></h3>
	<div class="cbi-section-node">
		<p><%:当前版本%>：<b id="cur-ver">v<%=cur_ver%></b></p>
		<p>
			<button type="button" class="cbi-button cbi-button-action" id="btn-check"><%:检查更新%></button>
			<button type="button" class="cbi-button cbi-button-apply" id="btn-update" disabled="disabled"><%:立即更新%></button>
			<span id="upd-msg" style="margin-left:10px;color:#666"></span>
		</p>
		<p class="cbi-section-descr">
			<%:检查更新会从下方更新地址读取最新版本号，发现新版本后可一键升级。%><br />
			<%:升级前会把关键文件备份到 /tmp/ouc-backup/，新版本下载到 /root/install-OUC-NetLogin.sh 覆盖同名文件后重新安装；安装失败会自动回滚。%><br />
			<%:路由器未联网时无法检查更新。%><br />
			<%:若自动更新失败，请手动下载并覆盖 /root/install-OUC-NetLogin.sh 文件并运行进行手动更新。%>
		</p>
		<p class="cbi-section-descr" style="word-break:break-all">
			<%:更新源（按顺序尝试，前一个失败才试下一个，全部失败时会提示检查网络；校园网对 GitHub 偶尔有限制）%>：<br />
			<span style="color:#888">
			<% if #url_list > 0 then %>
				<% for i = 1, #url_list do %><%=url_list[i]%><% if i < #url_list then %><br /><% end %><% end %>
			<% else %>
				<%:未找到 /usr/lib/ouc_autologin/update.urls，请重新运行安装脚本。%>
			<% end %>
			</span>
		</p>
	</div>
</div>

<script type="text/javascript">
(function () {
	var urls = {
		check: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "checkupdate")%>',
		update: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "doupdate")%>',
		status: '<%=luci.dispatcher.build_url("admin", "network", "ouc_autologin", "updatestatus")%>'
	};
	var btnCheck = document.getElementById('btn-check');
	var btnUpdate = document.getElementById('btn-update');
	var msg = document.getElementById('upd-msg');
	if (!btnCheck || !btnUpdate || !msg) return;

	var pollTimer = null;

	function show(text, color) {
		msg.textContent = text;
		msg.style.color = color || '#666';
	}

	function get(url, ok, fail) {
		var xhr = new XMLHttpRequest();
		xhr.open('GET', url + '?t=' + new Date().getTime(), true);
		xhr.onreadystatechange = function () {
			if (xhr.readyState !== 4) return;
			if (xhr.status === 200) { ok(xhr.responseText); }
			else if (fail) { fail(); }
		};
		xhr.send(null);
	}

	btnCheck.onclick = function () {
		btnCheck.disabled = true;
		btnUpdate.disabled = true;
		show('<%:正在检查更新...%>');
		get(urls.check, function (text) {
			btnCheck.disabled = false;
			var p = text.split('|');
			if (p[0] === 'NEW') {
				show('<%:发现新版本%> v' + p[1] + '，<%:当前%> v' + p[2], '#e67e22');
				btnUpdate.disabled = false;
			} else if (p[0] === 'LATEST') {
				show('<%:已是最新版本%> v' + p[1], '#2a7');
			} else {
				show(p[1] || '<%:检查更新失败%>', '#c00');
			}
		}, function () {
			btnCheck.disabled = false;
			show('<%:检查更新失败，请刷新页面重试。%>', '#c00');
		});
	};

	btnUpdate.onclick = function () {
		if (!confirm('<%:确定立即下载并安装新版本？更新期间 LuCI 页面会短暂断开，请勿断电。%>')) return;
		btnCheck.disabled = true;
		btnUpdate.disabled = true;
		show('<%:正在下载新版本...%>');
		get(urls.update, function (text) {
			var p = text.split('|');
			if (p[0] !== 'STARTED') {
				show(p[1] || text, '#c00');
				btnCheck.disabled = false;
				return;
			}
			show(p[1], '#666');
			startPoll();
		}, function () {
			/* uhttpd 可能正在重启，继续轮询状态 */
			startPoll();
		});
	};

	function startPoll() {
		if (pollTimer) return;
		var begin = new Date().getTime();
		pollTimer = setInterval(function () {
			if (new Date().getTime() - begin > 300000) {
				clearInterval(pollTimer); pollTimer = null;
				show('<%:更新时间过长，请刷新页面查看当前版本。%>', '#c00');
				btnCheck.disabled = false;
				return;
			}
			get(urls.status, function (text) {
				var p = text.split('|');
				if (p[0] === 'running') {
					show(p[1] || '<%:正在更新...%>');
				} else if (p[0] === 'done') {
					clearInterval(pollTimer); pollTimer = null;
					show(p[1], '#2a7');
					btnCheck.disabled = false;
					btnUpdate.disabled = true;
				} else if (p[0] === 'failed') {
					clearInterval(pollTimer); pollTimer = null;
					show(p[1], '#c00');
					btnCheck.disabled = false;
				}
			}, function () { /* 请求失败说明 uhttpd 正在重启，忽略继续轮询 */ });
		}, 2000);
	}
})();
</script>

<%+footer%>
UPDATEVIEW_EOF

# ---------------- 5.1 在线更新执行脚本 ----------------
cat > /usr/lib/ouc_autologin/selfupdate.sh <<'UPDATE_EOF'
#!/bin/sh
# OUC-NetLogin 在线更新执行脚本
# 由 LuCI「立即更新」按钮在后台调用，请勿手动执行。
# 流程：备份关键文件 -> 下载新版本到 /root 覆盖同名文件 -> 重跑安装 -> 失败回滚
# 安装脚本（install-OUC-NetLogin.sh）末尾本身会清理 LuCI 缓存、重启 uhttpd
# 与 ouc-net-autologin，这里不再重复，避免二次断连。

PATH=/usr/sbin:/usr/bin:/sbin:/bin
set +e

# 安装过程会重写本脚本，先把自己复制到 /tmp 再执行，避免读到被截断的内容
if [ "$1" != "--from-tmp" ]; then
	cp -f "$0" /tmp/ouc-selfupdate-run.sh 2>/dev/null &&
		exec sh /tmp/ouc-selfupdate-run.sh --from-tmp
fi

UPD_DIR=/var/run/ouc_autologin
STATUS=$UPD_DIR/update.status
BACKUP=/tmp/ouc-backup
DEST=/root/install-OUC-NetLogin.sh
TMP=$DEST.new

mkdir -p "$UPD_DIR"
say() { printf '%s|%s\n' "$1" "$2" >"$STATUS"; }

FILES="/usr/sbin/ouc-autologin
/etc/init.d/ouc-net-autologin
/usr/lib/ouc_autologin/selfupdate.sh
/usr/lib/ouc_autologin/version
/usr/lib/ouc_autologin/update.urls
/etc/config/ouc_autologin
/usr/lib/lua/luci/controller/ouc_autologin.lua
/usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua
/usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua
/usr/lib/lua/luci/view/ouc_autologin/intro.htm
/usr/lib/lua/luci/view/ouc_autologin/update.htm
/usr/lib/lua/luci/view/ouc_autologin/log.htm"

backup() {
	rm -rf "$BACKUP"
	mkdir -p "$BACKUP"
	for f in $FILES; do
		[ -f "$f" ] || continue
		mkdir -p "$BACKUP$(dirname "$f")" 2>/dev/null
		cp -f "$f" "$BACKUP$f" 2>/dev/null
	done
}

restore() {
	for f in $FILES; do
		[ -f "$BACKUP$f" ] || continue
		mkdir -p "$(dirname "$f")" 2>/dev/null
		cp -f "$BACKUP$f" "$f" 2>/dev/null
	done
	rm -rf /tmp/luci-indexcache /tmp/luci-modulecache 2>/dev/null
	/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1
	/etc/init.d/uhttpd restart >/dev/null 2>&1
}

# 仅用 HTTP 状态码 + 文件大小，避免把错误页当成脚本
fetch() {
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL --connect-timeout 6 -m 90 -o "$2" "$1" 2>/dev/null
	else
		wget -q -O "$2" -T 90 "$1" 2>/dev/null
	fi
}

# $1 是否大于 $2（逐段数字比较）
ver_gt() {
	awk -v a="$1" -v b="$2" 'BEGIN{
		n=split(a,x,"."); m=split(b,y,".");
		k=(n>m?n:m);
		for(i=1;i<=k;i++){ p=x[i]+0; q=y[i]+0; if(p>q) exit 0; if(p<q) exit 1 }
		exit 1
	}'
}

CUR="$(head -n 1 /usr/lib/ouc_autologin/version 2>/dev/null)"
[ -n "$CUR" ] || CUR="0.0.0"

say running "正在备份关键文件到 /tmp/ouc-backup/ ..."
backup

say running "正在下载新版本 ..."
OK=0
DL_START="$(date +%s)"
while IFS= read -r u; do
	case "$u" in
		""|"#"*) continue ;;
	esac
	# 多源依次尝试，总耗时上限 4 分钟
	[ $(( $(date +%s) - DL_START )) -lt 240 ] || break
	rm -f "$TMP"
	if fetch "$u" "$TMP" && [ -s "$TMP" ] \
		&& sh -n "$TMP" 2>/dev/null \
		&& grep -q 'OUC_VERSION=' "$TMP" 2>/dev/null
	then
		OK=1
		break
	fi
done < /usr/lib/ouc_autologin/update.urls

if [ "$OK" != "1" ]; then
	rm -f "$TMP"
	say failed "下载失败：无法获取新版本，请确认路由器已联网后重试"
	exit 1
fi

NEW="$(sed -n 's/^OUC_VERSION="\([^"]*\)".*/\1/p' "$TMP" | head -n 1)"
NEWDATE="$(sed -n 's/^OUC_RELEASE_DATE="\([^"]*\)".*/\1/p' "$TMP" | head -n 1)"
NEWDIGITS="$(printf '%s' "$NEWDATE" | tr -cd '0-9')"
if [ -n "$NEW" ] && [ -n "$NEWDIGITS" ]; then
	NEW="$NEW.$NEWDIGITS"
fi
[ -n "$NEW" ] || NEW="unknown"

if ! ver_gt "$NEW" "$CUR"; then
	rm -f "$TMP"
	say failed "当前已是最新版本（v$CUR），无需更新"
	exit 0
fi

# 覆盖 /root 下的同名文件
mv -f "$TMP" "$DEST"
chmod 755 "$DEST"

say running "正在安装 v$NEW ..."
if sh "$DEST" >/tmp/ouc-update.log 2>&1; then
	# 安装脚本末尾已清理 LuCI 缓存并重启 uhttpd 与服务，这里只做兜底
	rm -rf /tmp/luci-indexcache /tmp/luci-modulecache 2>/dev/null
	/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1
	DONE="$(head -n 1 /usr/lib/ouc_autologin/version 2>/dev/null)"
	if [ -n "$DONE" ] && ver_gt "$DONE" "$CUR"; then
		say done "更新完成，当前版本 v$DONE"
	else
		restore
		say failed "安装未生效（当前仍为 v${DONE:-$CUR}），已回滚"
		exit 1
	fi
else
	restore
	say failed "安装失败，已回滚到原版本（详见 /tmp/ouc-update.log）"
fi
exit 0
UPDATE_EOF

# ---------------- 6. 设置权限并启动 ----------------
echo "[6/6] 设置权限、清理缓存并启动服务..."

strip_cr /usr/sbin/ouc-autologin /etc/init.d/ouc-net-autologin \
	/usr/lib/ouc_autologin/selfupdate.sh \
	/usr/lib/lua/luci/controller/ouc_autologin.lua \
	/usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua \
	/usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua \
	/usr/lib/lua/luci/view/ouc_autologin/log.htm \
	/usr/lib/lua/luci/view/ouc_autologin/update.htm \
	/usr/lib/lua/luci/view/ouc_autologin/intro.htm

chmod 755 /usr/sbin/ouc-autologin
chmod 755 /etc/init.d/ouc-net-autologin
chmod 755 /usr/lib/ouc_autologin/selfupdate.sh
chmod 644 /usr/lib/lua/luci/controller/ouc_autologin.lua
chmod 644 /usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua
chmod 644 /usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua
chmod 644 /usr/lib/lua/luci/view/ouc_autologin/log.htm
chmod 644 /usr/lib/lua/luci/view/ouc_autologin/update.htm
chmod 644 /usr/lib/lua/luci/view/ouc_autologin/intro.htm

rm -rf /tmp/luci-indexcache /tmp/luci-modulecache

/etc/init.d/ouc-net-autologin enable >/dev/null 2>&1
/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1
/etc/init.d/uhttpd restart >/dev/null 2>&1

LAN_IP="$(uci -q get network.lan.ipaddr 2>/dev/null)"
[ -n "$LAN_IP" ] || LAN_IP="192.168.1.1"

echo ""
echo "=============================================="
echo "  [OK] 安装完成"
echo "=============================================="
echo "  网页入口：LuCI 后台 → 网络 → 校园网自动登录"
echo "  直接访问：http://$LAN_IP/cgi-bin/luci/admin/network/ouc_autologin"
echo ""
echo "  提示：多 WAN 聚合还需要自行配置 mwan3 负载均衡；"
echo "        使用校园网时请关闭「网络 - DHCP/DNS - 重绑定保护」，否则校园网无法使用"
if [ -f /root/autologin_multi_user.sh ]; then
	echo ""
	echo "  [提示] 检测到旧版脚本 /root/autologin_multi_user.sh，"
	echo "        如果已在「系统-启动项-本地启动脚本」或 「系统-计划任务」中添加过它的启动命令，"
	echo "        请先删除相关启动命令，否则会与本插件重复登录。"
fi
echo "=============================================="
exit 0
