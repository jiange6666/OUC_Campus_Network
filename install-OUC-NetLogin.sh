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
#    /usr/lib/lua/luci/controller/ouc_autologin.lua    LuCI 菜单入口与接口
#    /usr/lib/lua/luci/view/ouc_autologin/app.htm      LuCI 页面模板
#    /www/luci-static/resources/ouc-netlogin/app.css   自定义界面样式
#    /www/luci-static/resources/ouc-netlogin/app.js    自定义界面脚本（Vanilla JS）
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
OUC_VERSION="2.0"
OUC_RELEASE_DATE="2027-01-02 12:00"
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
	rm -rf /www/luci-static/resources/ouc-netlogin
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
mkdir -p /usr/lib/lua/luci/view/ouc_autologin
mkdir -p /www/luci-static/resources/ouc-netlogin

# 清理旧版 CBI 页面文件（从旧版升级时），保留用户配置与运行时脚本
rm -f /usr/lib/lua/luci/model/cbi/ouc_autologin/basic.lua
rm -f /usr/lib/lua/luci/model/cbi/ouc_autologin/auto.lua
rmdir /usr/lib/lua/luci/model/cbi/ouc_autologin 2>/dev/null
rm -f /usr/lib/lua/luci/view/ouc_autologin/intro.htm
rm -f /usr/lib/lua/luci/view/ouc_autologin/log.htm
rm -f /usr/lib/lua/luci/view/ouc_autologin/update.htm

cat > /usr/lib/lua/luci/controller/ouc_autologin.lua <<'CTRL_EOF'
module("luci.controller.ouc_autologin", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/ouc_autologin") then
		return
	end

	entry({"admin", "network", "ouc_autologin"},
		template("ouc_autologin/app"), _("OUC-NetLogin"), 60).leaf = true

	entry({"admin", "network", "ouc_autologin", "logdata"}, call("action_logdata")).leaf = true
	entry({"admin", "network", "ouc_autologin", "run"}, call("action_run")).leaf = true
	entry({"admin", "network", "ouc_autologin", "clearlog"}, call("action_clearlog")).leaf = true
	entry({"admin", "network", "ouc_autologin", "status"}, call("action_status")).leaf = true
	entry({"admin", "network", "ouc_autologin", "version"}, call("action_version")).leaf = true
	entry({"admin", "network", "ouc_autologin", "checkupdate"}, call("action_checkupdate")).leaf = true
	entry({"admin", "network", "ouc_autologin", "doupdate"}, call("action_doupdate")).leaf = true
	entry({"admin", "network", "ouc_autologin", "updatestatus"}, call("action_updatestatus")).leaf = true
	entry({"admin", "network", "ouc_autologin", "config"}, call("action_config")).leaf = true
	entry({"admin", "network", "ouc_autologin", "save"}, call("action_save")).leaf = true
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

local function read_lines(path)
	local out = {}
	local _ok, _fs = pcall(require, "nixio.fs")
	if not _ok or not _fs.access(path) then
		return out
	end
	local data = _fs.readfile(path) or ""
	for line in data:gmatch("[^\r\n]+") do
		out[#out + 1] = line
	end
	return out
end

------------------------------------------------------------------
-- JSON 兼容层
-- 不依赖单一 LuCI JSON 库：优先 luci.jsonc（luci-lib-jsonc，现代 LuCI 自带），
-- 其次旧版 luci.json（luci-lib-json），都不可用时用内置纯 Lua 编解码兜底。
------------------------------------------------------------------
local function _json_escape(s)
	s = tostring(s)
	s = s:gsub('[%z\1-\31\\"]', function(c)
		if c == '"' then return '\\"' end
		if c == '\\' then return '\\\\' end
		if c == '\b' then return '\\b' end
		if c == '\f' then return '\\f' end
		if c == '\n' then return '\\n' end
		if c == '\r' then return '\\r' end
		if c == '\t' then return '\\t' end
		return string.format('\\u%04x', string.byte(c))
	end)
	return '"' .. s .. '"'
end

local function _json_enc(v)
	local tv = type(v)
	if tv == "boolean" then
		return v and "true" or "false"
	elseif tv == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "null" end
		return tostring(v)
	elseif tv == "string" then
		return _json_escape(v)
	elseif tv == "table" then
		local n, isarr = 0, true
		for k in pairs(v) do
			n = n + 1
			if type(k) ~= "number" then isarr = false end
		end
		if n == 0 then return "{}" end
		if isarr and n == #v then
			local out = {}
			for i = 1, #v do out[i] = _json_enc(v[i]) end
			return "[" .. table.concat(out, ",") .. "]"
		end
		local out = {}
		for k, val in pairs(v) do
			out[#out + 1] = _json_escape(tostring(k)) .. ":" .. _json_enc(val)
		end
		return "{" .. table.concat(out, ",") .. "}"
	end
	return "null"
end

local function _json_utf8(cp)
	if cp < 0x80 then
		return string.char(cp)
	elseif cp < 0x800 then
		return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
	elseif cp < 0x10000 then
		return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
	end
	return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
		0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function _json_dec(str)
	local pos, len = 1, #str
	local function fail() error("json decode error at " .. pos, 0) end
	local function ws()
		local _, e = str:find("^[ \t\r\n]*", pos)
		pos = e + 1
	end
	local parse_value

	local function parse_string()
		pos = pos + 1
		local buf = {}
		while true do
			local c = str:sub(pos, pos)
			if c == "" then fail() end
			if c == '"' then
				pos = pos + 1
				break
			end
			if c == "\\" then
				local n = str:sub(pos + 1, pos + 1)
				if n == "u" then
					local code = tonumber(str:sub(pos + 2, pos + 5), 16)
					if not code then fail() end
					pos = pos + 6
					if code >= 0xD800 and code <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
						local low = tonumber(str:sub(pos + 2, pos + 5), 16)
						if low and low >= 0xDC00 and low <= 0xDFFF then
							code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
							pos = pos + 6
						end
					end
					buf[#buf + 1] = _json_utf8(code)
				else
					local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
					buf[#buf + 1] = map[n] or n
					pos = pos + 2
				end
			else
				buf[#buf + 1] = c
				pos = pos + 1
			end
		end
		return table.concat(buf)
	end

	local function parse_number()
		local s2, e2 = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
		if not s2 then fail() end
		local num = tonumber(str:sub(s2, e2))
		if not num then fail() end
		pos = e2 + 1
		return num
	end

	parse_value = function()
		ws()
		local c = str:sub(pos, pos)
		if c == "" then fail() end
		if c == '"' then
			return parse_string()
		elseif c == "{" then
			pos = pos + 1
			local obj = {}
			ws()
			if str:sub(pos, pos) == "}" then pos = pos + 1 return obj end
			while true do
				ws()
				if str:sub(pos, pos) ~= '"' then fail() end
				local k = parse_string()
				ws()
				if str:sub(pos, pos) ~= ":" then fail() end
				pos = pos + 1
				obj[k] = parse_value()
				ws()
				local d = str:sub(pos, pos)
				if d == "," then
					pos = pos + 1
				elseif d == "}" then
					pos = pos + 1
					break
				else
					fail()
				end
			end
			return obj
		elseif c == "[" then
			pos = pos + 1
			local arr = {}
			ws()
			if str:sub(pos, pos) == "]" then pos = pos + 1 return arr end
			while true do
				arr[#arr + 1] = parse_value()
				ws()
				local d = str:sub(pos, pos)
				if d == "," then
					pos = pos + 1
				elseif d == "]" then
					pos = pos + 1
					break
				else
					fail()
				end
			end
			return arr
		elseif c == "t" and str:sub(pos, pos + 3) == "true" then
			pos = pos + 4
			return true
		elseif c == "f" and str:sub(pos, pos + 4) == "false" then
			pos = pos + 5
			return false
		elseif c == "n" and str:sub(pos, pos + 3) == "null" then
			pos = pos + 4
			return nil
		elseif c == "-" or c:find("%d") then
			return parse_number()
		end
		fail()
	end

	local val = parse_value()
	ws()
	if pos <= len then fail() end
	return val
end

local function json_encode(t)
	local ok, jc = pcall(require, "luci.jsonc")
	if ok and type(jc) == "table" and jc.stringify then
		local ok2, s = pcall(jc.stringify, t)
		if ok2 and type(s) == "string" then return s end
	end
	local ok3, jl = pcall(require, "luci.json")
	if ok3 and type(jl) == "table" and jl.encode then
		local ok4, s = pcall(jl.encode, t)
		if ok4 and type(s) == "string" then return s end
	end
	return _json_enc(t)
end

local function json_decode(s)
	local ok, jc = pcall(require, "luci.jsonc")
	if ok and type(jc) == "table" then
		if type(jc.parse) == "function" then
			local ok2, v = pcall(jc.parse, s)
			if ok2 and type(v) == "table" then return v end
		end
		if type(jc.new) == "function" then
			local ok3, v = pcall(function() return jc.new():parse(s) end)
			if ok3 and type(v) == "table" then return v end
		end
	end
	local ok4, jl = pcall(require, "luci.json")
	if ok4 and type(jl) == "table" and type(jl.decode) == "function" then
		local ok5, v = pcall(jl.decode, s)
		if ok5 and type(v) == "table" then return v end
	end
	if type(s) ~= "string" then return nil end
	local ok6, v = pcall(_json_dec, s)
	if ok6 and type(v) == "table" then return v end
	return nil
end

local function json_out(t)
	luci.http.prepare_content("application/json; charset=utf-8")
	luci.http.write(json_encode(t))
end

------------------------------------------------------------------
-- 配置读写（供新的前端页面使用）
------------------------------------------------------------------
local GLOBAL_DEFAULTS = {
	enabled = "0",
	boot_delay = "30",
	ssl_skip = "0",
	bind_target = "auto",
	portal = "https://xha.ouc.edu.cn:802",
	jsversion = "4.1",
	terminal_type = "1",
	login_method = "1",
	lang = "zh-cn",
	retry_count = "10",
	retry_interval = "5",
	auto_enabled = "1",
	periodic_enabled = "0",
	periodic_interval = "120",
	mwan3_enabled = "0",
	mwan3_delay = "50",
	reboot_enabled = "0",
	reboot_cycle = "daily",
	reboot_weekday = "1",
	reboot_day = "1",
	reboot_time = "05:10",
}

-- 只列出「网络 - 接口」中已创建的逻辑接口（wan、wan2 等），并保留账号中已保存的旧值
local function iface_list(uci)
	local list, seen = {}, {}
	local function add(name, dev)
		if name and name ~= "" and name ~= "loopback"
			and name:match("^[%w%._%-]+$") and not seen[name] then
			seen[name] = true
			list[#list + 1] = { name = name, dev = dev or "" }
		end
	end
	uci:foreach("network", "interface", function(sec)
		local name = sec[".name"]
		if name ~= "loopback" and name ~= "lan" then
			add(name, sec.device or sec.ifname)
		end
	end)
	uci:foreach("ouc_autologin", "account", function(sec)
		add(sec.interface, "")
	end)
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

local function local_version()
	local l = read_lines("/usr/lib/ouc_autologin/version")
	return l[1] or "0.0.0"
end

local function build_config()
	local uci = require("luci.model.uci").cursor()
	local g = {}
	for k, def in pairs(GLOBAL_DEFAULTS) do
		local cur = uci:get("ouc_autologin", "global", k)
		if cur == nil or cur == "" then
			cur = def
		end
		g[k] = tostring(cur)
	end

	local accounts = {}
	uci:foreach("ouc_autologin", "account", function(sec)
		local en = sec.enabled
		if en == nil or en == "" then en = "1" end
		accounts[#accounts + 1] = {
			id = sec[".name"],
			enabled = tostring(en),
			interface = sec.interface or "",
			username = sec.username or "",
			password = sec.password or "",
			bind_mode = sec.bind_mode or "iface",
			custom_ip = sec.custom_ip or "",
			custom_mac = sec.custom_mac or "",
		}
	end)

	return {
		version = local_version(),
		enabled = (g.enabled == "1"),
		global = g,
		accounts = accounts,
		interfaces = iface_list(uci),
		urls = read_lines("/usr/lib/ouc_autologin/update.urls"),
	}
end

function action_config()
	local ok, res = pcall(build_config)
	if not ok then
		-- 不直接抛 500，让页面能显示具体错误信息，方便排查
		json_out({ ok = false, error = "服务端错误：" .. tostring(res) })
		return
	end
	json_out(res)
end

function action_save()
	local out = { ok = false }

	local raw = luci.http.formvalue("data")
	if not raw or raw == "" then
		out.error = "请求数据为空"
		json_out(out)
		return
	end
	local data = json_decode(raw)
	if type(data) ~= "table" then
		out.error = "数据格式错误"
		json_out(out)
		return
	end

	local function str(v, def)
		if v == nil then return def or "" end
		if type(v) == "boolean" then return v and "1" or "0" end
		return tostring(v)
	end
	local function is_uint(s) return type(s) == "string" and s:match("^%d+$") ~= nil end

	local g = {
		enabled = str(data.enabled, "0"),
		boot_delay = str(data.boot_delay, ""),
		ssl_skip = str(data.ssl_skip, "0"),
		bind_target = str(data.bind_target, "auto"),
		auto_enabled = str(data.auto_enabled, "1"),
		retry_count = str(data.retry_count, ""),
		retry_interval = str(data.retry_interval, ""),
		periodic_enabled = str(data.periodic_enabled, "0"),
		periodic_interval = str(data.periodic_interval, ""),
		mwan3_enabled = str(data.mwan3_enabled, "0"),
		mwan3_delay = str(data.mwan3_delay, ""),
		reboot_enabled = str(data.reboot_enabled, "0"),
		reboot_cycle = str(data.reboot_cycle, "daily"),
		reboot_weekday = str(data.reboot_weekday, "1"),
		reboot_day = str(data.reboot_day, ""),
		reboot_time = str(data.reboot_time, ""),
	}

	local function fail(msg)
		out.ok = false
		out.error = msg
		json_out(out)
	end

	for _, k in ipairs({ "enabled", "ssl_skip", "auto_enabled", "periodic_enabled", "mwan3_enabled", "reboot_enabled" }) do
		if g[k] ~= "0" and g[k] ~= "1" then g[k] = "0" end
	end
	if not is_uint(g.boot_delay) then fail("开机启动延时必须为非负整数") return end
	if not is_uint(g.retry_count) then fail("开机登录尝试次数必须为非负整数") return end
	if not is_uint(g.retry_interval) then fail("每次尝试间隔必须为非负整数") return end
	if not is_uint(g.periodic_interval) then fail("定时登录间隔必须为非负整数") return end
	if not is_uint(g.mwan3_delay) then fail("重启延时必须为非负整数") return end
	if not is_uint(g.reboot_day) or tonumber(g.reboot_day) < 1 or tonumber(g.reboot_day) > 28 then
		fail("每月几号需为 1-28 之间的整数") return
	end
	if not g.reboot_time:match("^%d%d?:%d%d$") then fail("重启时间格式应为 时:分（如 05:10）") return end
	if g.reboot_cycle ~= "daily" and g.reboot_cycle ~= "weekly" and g.reboot_cycle ~= "monthly" then
		fail("重启周期取值无效") return
	end
	if not g.reboot_weekday:match("^[0-6]$") then fail("星期取值无效") return end
	if g.bind_target ~= "auto" and g.bind_target ~= "device" and g.bind_target ~= "ip" then
		fail("登录出接口方式取值无效") return
	end

	local list = data.accounts
	if type(list) ~= "table" then list = {} end
	local accounts = {}
	for i, a in ipairs(list) do
		if type(a) ~= "table" then a = {} end
		local acc = {
			id = a.id and tostring(a.id) or nil,
			enabled = str(a.enabled, "1"),
			interface = str(a.interface, ""),
			username = str(a.username, ""),
			password = str(a.password, ""),
			bind_mode = str(a.bind_mode, "iface"),
			custom_ip = str(a.custom_ip, ""),
			custom_mac = str(a.custom_mac, ""),
		}
		if acc.enabled ~= "0" then acc.enabled = "1" end
		if acc.username == "" then
			fail(string.format("账号列表第 %d 行：学号/账号不能为空", i)) return
		end
		if acc.bind_mode ~= "iface" and acc.bind_mode ~= "iponly" and acc.bind_mode ~= "zero" and acc.bind_mode ~= "custom" then
			fail(string.format("账号列表第 %d 行：绑定模式取值无效", i)) return
		end
		if acc.bind_mode == "custom" and acc.custom_ip ~= "" then
			local a1, a2, a3, a4 = acc.custom_ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
			if not a1 or tonumber(a1) > 255 or tonumber(a2) > 255 or tonumber(a3) > 255 or tonumber(a4) > 255 then
				fail(string.format("账号列表第 %d 行：自定义 IP 格式不正确", i)) return
			end
		end
		accounts[#accounts + 1] = acc
	end

	local uci = require("luci.model.uci").cursor()
	local existing = {}
	uci:foreach("ouc_autologin", "account", function(sec)
		existing[sec[".name"]] = true
	end)

	local function setopt(sec, k, v)
		if v == nil or v == "" then
			uci:delete("ouc_autologin", sec, k)
		else
			uci:set("ouc_autologin", sec, k, v)
		end
	end

	local keep = {}
	for _, acc in ipairs(accounts) do
		local secname
		if acc.id and existing[acc.id] then
			secname = acc.id
		else
			secname = uci:add("ouc_autologin", "account")
		end
		if secname then
			keep[secname] = true
			setopt(secname, "enabled", acc.enabled)
			setopt(secname, "interface", acc.interface)
			setopt(secname, "username", acc.username)
			setopt(secname, "password", acc.password)
			setopt(secname, "bind_mode", acc.bind_mode)
			setopt(secname, "custom_ip", acc.custom_ip)
			setopt(secname, "custom_mac", acc.custom_mac)
		end
	end
	for name in pairs(existing) do
		if not keep[name] then
			uci:delete("ouc_autologin", name)
		end
	end
	for k, v in pairs(g) do
		uci:set("ouc_autologin", "global", k, v)
	end
	uci:commit("ouc_autologin")

	local apply = false
	if data.apply == true or data.apply == "1" or data.apply == 1 then apply = true end
	if apply then
		if g.enabled == "1" then
			luci.sys.call("/etc/init.d/ouc-net-autologin restart >/dev/null 2>&1")
		else
			-- 插件未启用时彻底停用：停止守护进程并清空日志与状态
			luci.sys.call("/etc/init.d/ouc-net-autologin stop >/dev/null 2>&1")
			luci.sys.call("rm -f /var/log/ouc_autologin.log; rm -rf /var/run/ouc_autologin /var/run/ouc-autologin.pid")
		end
	end

	local cfg = build_config()
	cfg.ok = true
	cfg.applied = apply
	json_out(cfg)
end

------------------------------------------------------------------
-- 日志 / 手动登录 / 状态
------------------------------------------------------------------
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
			local data = fs.read(tmp) or ""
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

cat > /usr/lib/lua/luci/view/ouc_autologin/app.htm <<'APPHTM_EOF'
<%
	local uci = require("luci.model.uci").cursor()
	local cur_ver = "0.0.0"
	local _ok, _fs = pcall(require, "nixio.fs")
	if _ok and _fs.access("/usr/lib/ouc_autologin/version") then
		for _l in ((_fs.readfile("/usr/lib/ouc_autologin/version") or ""):gmatch("[^\r\n]+")) do
			cur_ver = _l
			break
		end
	end
	local base = luci.dispatcher.build_url("admin", "network", "ouc_autologin")
%>
<%+header%>

<link rel="stylesheet" href="<%=resource%>/ouc-netlogin/app.css?v=<%=cur_ver%>" />
<div id="oucnl-app" class="oucnl-app"></div>
<noscript>
	<div class="oucnl-app" style="margin-top:20px;padding:20px">此页面需要启用 JavaScript 才能显示。</div>
</noscript>

<script type="text/javascript">
	window.OUCNL_BASE = "<%=base%>";
</script>
<script type="text/javascript" src="<%=resource%>/ouc-netlogin/app.js?v=<%=cur_ver%>"></script>

<%+footer%>
APPHTM_EOF

cat > /www/luci-static/resources/ouc-netlogin/app.css <<'APPCSS_EOF'
/* ============================================================
   OUC-NetLogin · LuCI 自定义界面样式（纯 CSS，无外部依赖）
   所有样式限定在 .oucnl-app 作用域内，避免影响 LuCI 主题
   ============================================================ */

.oucnl-app {
  --oc-bg: #f3f6fc;
  --oc-card: #ffffff;
  --oc-border: rgba(27, 36, 55, .08);
  --oc-sep: rgba(27, 36, 55, .085);
  --oc-text: #1b2437;
  --oc-text-2: #6b7688;
  --oc-text-3: #97a2b5;
  --oc-accent: #2f6bff;
  --oc-accent-hover: #1e55e0;
  --oc-accent-fg: #ffffff;
  --oc-accent-ring: rgba(47, 107, 255, .22);
  --oc-accent-weak: rgba(47, 107, 255, .10);
  --oc-danger: #d93a3a;
  --oc-danger-bg: rgba(217, 58, 58, .09);
  --oc-danger-border: rgba(217, 58, 58, .22);
  --oc-success: #168a4d;
  --oc-warn: #b26a00;
  --oc-hover: rgba(47, 107, 255, .06);
  --oc-input-bg: #ffffff;
  --oc-input-border: rgba(27, 36, 55, .15);
  --oc-input-disabled-bg: #eef1f7;
  --oc-switch-off: rgba(120, 120, 128, .30);
  --oc-shadow: 0 1px 2px rgba(27, 36, 55, .04), 0 6px 18px rgba(27, 36, 55, .045);
  --oc-seg-bg: rgba(47, 107, 255, .085);
  --oc-seg-active: #ffffff;
  --oc-log-bg: #101216;
  --oc-log-text: #d6dce5;
  --oc-log-border: rgba(255, 255, 255, .07);
  --oc-redcap: #d93025;
  --oc-greencap: #1e7e34;
  --oc-bluecap: #1565c0;
  --oc-toast-bg: #1f2023;
  --oc-toast-fg: #ffffff;

  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "HarmonyOS Sans SC", "Microsoft YaHei UI", "Microsoft YaHei", system-ui, "Segoe UI", Roboto, sans-serif;
  font-size: 14px;
  line-height: 1.5;
  color: var(--oc-text);
  background: var(--oc-bg);
  border-radius: 18px;
  padding: 22px 24px 10px;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
  position: relative;
}

.oucnl-app[data-theme="dark"] {
  --oc-bg: #10131a;
  --oc-card: #191e29;
  --oc-border: rgba(255, 255, 255, .075);
  --oc-sep: rgba(255, 255, 255, .07);
  --oc-text: #eef2f9;
  --oc-text-2: #a4aec2;
  --oc-text-3: #74809a;
  --oc-accent: #4f86ff;
  --oc-accent-hover: #6c9bff;
  --oc-accent-fg: #ffffff;
  --oc-accent-ring: rgba(79, 134, 255, .30);
  --oc-accent-weak: rgba(79, 134, 255, .15);
  --oc-danger: #ff7b72;
  --oc-danger-bg: rgba(255, 123, 114, .12);
  --oc-danger-border: rgba(255, 123, 114, .28);
  --oc-success: #56d364;
  --oc-warn: #e3b341;
  --oc-hover: rgba(255, 255, 255, .06);
  --oc-input-bg: #202736;
  --oc-input-border: rgba(255, 255, 255, .13);
  --oc-input-disabled-bg: #161b24;
  --oc-switch-off: rgba(120, 120, 128, .42);
  --oc-shadow: 0 1px 2px rgba(0, 0, 0, .3), 0 8px 22px rgba(0, 0, 0, .22);
  --oc-seg-bg: rgba(255, 255, 255, .07);
  --oc-seg-active: #2b3650;
  --oc-log-bg: #0a0d13;
  --oc-log-text: #d6dce5;
  --oc-log-border: rgba(255, 255, 255, .07);
  --oc-redcap: #ff7b72;
  --oc-greencap: #56d364;
  --oc-bluecap: #79c0ff;
  --oc-toast-bg: #2b2d33;
  --oc-toast-fg: #ffffff;
}

.oucnl-app *,
.oucnl-app *::before,
.oucnl-app *::after { box-sizing: border-box; }

.oucnl-app :where(h1, h2, h3, h4, p, ul, ol, pre, dl, dd) { margin: 0; padding: 0; border: 0; background: none; color: inherit; font: inherit; }
.oucnl-app a { color: var(--oc-accent); text-decoration: none; }
.oucnl-app a:hover { text-decoration: underline; }
.oucnl-app table { border-collapse: separate; border-spacing: 0; width: 100%; background: none; }
.oucnl-app [hidden] { display: none !important; }

.oucnl-app :where(button) {
  appearance: none;
  -webkit-appearance: none;
  border: 0;
  margin: 0;
  background: none;
  padding: 0;
  font: inherit;
  color: inherit;
  line-height: inherit;
  cursor: pointer;
  box-shadow: none;
  text-transform: none;
  min-height: 0;
  width: auto;
}
.oucnl-app input, .oucnl-app select { font: inherit; color: inherit; margin: 0; }

/* ---------------- 顶部 ---------------- */
.oc-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 14px; flex-wrap: wrap; }
.oc-brand { display: flex; align-items: center; gap: 14px; min-width: 0; }
.oc-logo {
  width: 46px; height: 46px; flex: none; border-radius: 13px;
  background: #003f98 url("data:image/png;base64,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") center / cover no-repeat;
  box-shadow: 0 8px 18px rgba(47, 107, 255, .28), inset 0 0 0 1px rgba(255, 255, 255, .12);
  overflow: hidden;
}
.oc-title { font-size: 20px; font-weight: 700; letter-spacing: .2px; line-height: 1.35; overflow-wrap: anywhere; }
.oc-sub { margin-top: 3px; font-size: 13px; color: var(--oc-text-2); line-height: 1.6; }
.oc-head-tools { display: flex; align-items: center; gap: 8px; }
.oc-iconbtn {
  width: 36px; height: 36px; border-radius: 10px;
  border: 1px solid var(--oc-border); background: var(--oc-card);
  display: inline-flex; align-items: center; justify-content: center;
  color: var(--oc-text-2);
  transition: background .15s, color .15s;
}
.oc-iconbtn:hover { background: var(--oc-hover); color: var(--oc-text); }
.oc-iconbtn svg { width: 18px; height: 18px; }

/* ---------------- 标签栏 ---------------- */
.oc-nav { margin-top: 18px; display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; }
.oc-tabs {
  display: inline-flex; align-items: center; gap: 2px; padding: 3px;
  background: var(--oc-seg-bg); border-radius: 11px; max-width: 100%;
}
.oc-tab {
  padding: 7px 14px; border-radius: 8px; font-size: 13.5px; font-weight: 550;
  color: var(--oc-text-2); white-space: nowrap;
  transition: background .18s, color .18s, box-shadow .18s;
}
.oc-tab:hover { color: var(--oc-text); }
.oc-tab.is-active {
  background: var(--oc-seg-active); color: var(--oc-accent);
  box-shadow: 0 1px 3px rgba(0, 0, 0, .14), 0 1px 0 rgba(0, 0, 0, .03);
}

/* ---------------- 主体 / 卡片 ---------------- */
.oc-main { margin-top: 16px; }
.oc-grid { display: grid; grid-template-columns: repeat(12, minmax(0, 1fr)); gap: 14px; align-items: start; }
.oc-col-12 { grid-column: span 12; }
.oc-col-7 { grid-column: span 7; }
.oc-col-5 { grid-column: span 5; }

.oc-card {
  background: var(--oc-card);
  border: 1px solid var(--oc-border);
  border-radius: 14px;
  padding: 16px 18px 14px;
  box-shadow: var(--oc-shadow);
  min-width: 0;
}
.oc-card.is-flush { padding-bottom: 8px; }
.oc-card-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; margin-bottom: 2px; }
.oc-card-title { display: flex; align-items: center; gap: 8px; font-size: 14.5px; font-weight: 650; letter-spacing: .1px; }
.oc-card-title svg { width: 17px; height: 17px; color: var(--oc-accent); flex: none; }
.oc-card-desc { margin: 4px 0 4px; font-size: 12.5px; color: var(--oc-text-2); line-height: 1.65; }
.oc-card-body { margin-top: 4px; }

/* ---------------- 设置行 ---------------- */
.oc-row { display: flex; align-items: flex-start; gap: 18px; padding: 12px 0; border-top: 1px solid var(--oc-sep); }
.oc-card-body > .oc-row:first-child { border-top: 0; }
.oc-row-info { flex: 1 1 auto; min-width: 0; }
.oc-row-label { font-size: 13.5px; font-weight: 550; color: var(--oc-text); }
.oc-row-desc { margin-top: 2px; font-size: 12.5px; color: var(--oc-text-2); line-height: 1.65; }
.oc-row-ctrl { flex: 0 0 auto; display: flex; align-items: center; gap: 8px; padding-top: 1px; max-width: 60%; }
.oc-row-ctrl.is-wide { max-width: 62%; flex: 1 1 240px; }
.oc-row-ctrl.is-wide .oc-input { width: 100%; }
.oc-muted { font-size: 13px; color: var(--oc-text-2); }

/* ---------------- 开关 ---------------- */
.oc-switch { position: relative; display: inline-flex; width: 42px; height: 25px; flex: none; cursor: pointer; }
.oc-switch input { position: absolute; opacity: 0; width: 0; height: 0; pointer-events: none; }
.oc-switch .oc-track {
  position: absolute; inset: 0; border-radius: 999px;
  background: var(--oc-switch-off); transition: background .18s;
}
.oc-switch .oc-knob {
  position: absolute; top: 2px; left: 2px; width: 21px; height: 21px; border-radius: 50%;
  background: #fff; pointer-events: none;
  box-shadow: 0 1px 3px rgba(0, 0, 0, .32), 0 0 0 .5px rgba(0, 0, 0, .06);
  transition: transform .18s cubic-bezier(.3, .7, .4, 1);
}
.oc-switch input:checked ~ .oc-track { background: var(--oc-accent); }
.oc-switch input:checked ~ .oc-knob { transform: translateX(17px); }
.oc-switch input:focus-visible ~ .oc-track { box-shadow: 0 0 0 3px var(--oc-accent-ring); }
.oc-switch input:disabled ~ .oc-track { opacity: .45; }

/* ---------------- 输入控件 ---------------- */
.oc-input, .oc-select {
  height: 34px; padding: 0 10px; border-radius: 8px;
  border: 1px solid var(--oc-input-border);
  background: var(--oc-input-bg);
  font-size: 13.5px; outline: none;
  transition: border-color .15s, box-shadow .15s, background .15s;
  max-width: 100%;
}
.oc-select { padding-right: 26px; appearance: none; -webkit-appearance: none;
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='12' height='12' viewBox='0 0 24 24' fill='none' stroke='%238b8b92' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='m6 9 6 6 6-6'/%3E%3C/svg%3E");
  background-repeat: no-repeat; background-position: right 8px center;
}
.oc-input:focus, .oc-select:focus { border-color: var(--oc-accent); box-shadow: 0 0 0 3px var(--oc-accent-ring); }
.oc-input::placeholder { color: var(--oc-text-3); }
.oc-input:disabled, .oc-select:disabled, .oc-input[readonly] {
  background: var(--oc-input-disabled-bg); color: var(--oc-text-3);
  border-color: var(--oc-border); cursor: default;
}
.oc-input[readonly]:focus { border-color: var(--oc-border); box-shadow: none; }
.oucnl-app input[type="number"] { appearance: textfield; -moz-appearance: textfield; }
.oucnl-app input[type="number"]::-webkit-outer-spin-button,
.oucnl-app input[type="number"]::-webkit-inner-spin-button { -webkit-appearance: none; margin: 0; }

.oc-w-xs { width: 90px; }
.oc-w-sm { width: 120px; }
.oc-w-md { width: 220px; }
.oc-w-lg { width: 300px; }

/* ---------------- 按钮 ---------------- */
.oc-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 6px;
  height: 34px; padding: 0 14px; border-radius: 9px;
  font-size: 13.5px; font-weight: 550; white-space: nowrap;
  border: 1px solid transparent;
  transition: background .15s, border-color .15s, opacity .15s, transform .05s, color .15s;
  user-select: none;
}
.oc-btn:active:not([disabled]) { transform: translateY(.5px); }
.oc-btn svg { width: 15px; height: 15px; flex: none; }
.oc-btn[disabled] { opacity: .45; cursor: not-allowed; }
.oc-btn-primary { background: var(--oc-accent); color: var(--oc-accent-fg); }
.oc-btn-primary:hover:not([disabled]) { background: var(--oc-accent-hover); }
.oc-btn-ghost { background: var(--oc-card); border-color: var(--oc-input-border); color: var(--oc-text); }
.oc-btn-ghost:hover:not([disabled]) { background: var(--oc-hover); }
.oc-btn-quiet { background: transparent; color: var(--oc-text-2); }
.oc-btn-quiet:hover:not([disabled]) { background: var(--oc-hover); color: var(--oc-text); }
.oc-btn-danger-quiet { background: transparent; color: var(--oc-danger); }
.oc-btn-danger-quiet:hover:not([disabled]) { background: var(--oc-danger-bg); }
.oc-btn-sm { height: 30px; padding: 0 10px; font-size: 12.5px; border-radius: 8px; }
.oc-btn-lg { height: 42px; padding: 0 18px; font-size: 14px; border-radius: 11px; }
.oc-btn-block { width: 100%; }

/* ---------------- 说明区 ---------------- */
.oc-intro { font-size: 13px; line-height: 1.95; color: var(--oc-text); }
.oc-intro b { font-weight: 600; }
.oc-cap-red { color: var(--oc-redcap); font-weight: 650; }
.oc-cap-green { color: var(--oc-greencap); font-weight: 650; }
.oc-cap-blue { color: var(--oc-bluecap); font-weight: 650; }
.oc-links { color: var(--oc-text-2); }
.oc-links a { color: var(--oc-accent); }
.oc-hr { height: 1px; margin: 10px 0; background: var(--oc-sep); border: 0; }
.oc-meta { font-size: 12.5px; color: var(--oc-text-2); line-height: 1.8; overflow-wrap: anywhere; }

.oc-msg { margin-top: 10px; min-height: 18px; font-size: 12.5px; color: var(--oc-text-2); line-height: 1.55; overflow-wrap: anywhere; }
.oc-msg.is-ok { color: var(--oc-success); }
.oc-msg.is-err { color: var(--oc-danger); }
.oc-msg.is-warn { color: var(--oc-warn); }
.oc-alert-danger {
  margin-top: 10px; padding: 9px 12px; border-radius: 10px;
  background: var(--oc-danger-bg); border: 1px solid var(--oc-danger-border);
  color: var(--oc-danger); font-size: 12.5px; font-weight: 550; line-height: 1.6;
}

/* ---------------- 账号表格 ---------------- */
.oc-table-wrap { margin: 4px -6px 0; padding: 0 6px 4px; overflow-x: auto; }
.oc-table { width: 100%; min-width: 940px; }
.oc-table th {
  padding: 8px 6px; font-size: 12px; font-weight: 550; color: var(--oc-text-2);
  text-align: left; white-space: nowrap;
}
.oc-table td { padding: 6px; border-top: 1px solid var(--oc-sep); vertical-align: middle; }
.oc-table .oc-input, .oc-table .oc-select { width: 100%; height: 32px; padding: 0 8px; font-size: 13px; border-radius: 7px; }
.oc-table .oc-select { padding-right: 24px; background-position: right 6px center; }
.oc-table .oc-col-check { width: 48px; }
.oc-table .oc-col-del { width: 62px; text-align: right; }
.oc-table .oc-td-check { text-align: left; }
.oc-table .oc-td-del { text-align: right; }
.oc-table th:nth-child(2), .oc-table td:nth-child(2) { min-width: 146px; }
.oc-table th:nth-child(3), .oc-table td:nth-child(3) { min-width: 122px; }
.oc-table th:nth-child(4), .oc-table td:nth-child(4) { min-width: 122px; }
.oc-table th:nth-child(5), .oc-table td:nth-child(5) { min-width: 200px; }
.oc-table th:nth-child(6), .oc-table td:nth-child(6) { min-width: 124px; }
.oc-table th:nth-child(7), .oc-table td:nth-child(7) { min-width: 124px; }
.oc-table-actions { display: flex; align-items: center; gap: 10px; margin-top: 10px; padding-top: 12px; border-top: 1px solid var(--oc-sep); }

/* ---------------- 底部操作栏 ---------------- */
.oc-footbar {
  position: sticky; bottom: 0; z-index: 6;
  display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap;
  margin: 16px -24px 0; padding: 12px 24px 14px;
  background: linear-gradient(to top, var(--oc-bg) 74%, rgba(0, 0, 0, 0));
  border-radius: 0 0 18px 18px;
}
.oc-foot-status { font-size: 12.5px; color: var(--oc-text-2); display: flex; align-items: center; gap: 6px; min-height: 18px; }
.oc-foot-status .oc-dot { width: 7px; height: 7px; border-radius: 50%; background: var(--oc-warn); display: none; }
.oc-foot-status.is-dirty .oc-dot { display: inline-block; }
.oc-foot-actions { display: flex; align-items: center; gap: 10px; }

/* ---------------- 日志 ---------------- */
.oc-toolbar { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
.oc-toolbar .oc-toolbar-grow { flex: 1 1 auto; }
.oc-logbox {
  margin-top: 12px; padding: 14px 16px; border-radius: 12px;
  background: var(--oc-log-bg); color: var(--oc-log-text);
  border: 1px solid var(--oc-log-border);
  font-family: ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, "Liberation Mono", monospace;
  font-size: 12px; line-height: 1.65; white-space: pre-wrap; word-break: break-all;
  max-height: 58vh; min-height: 180px; overflow: auto;
  tab-size: 4;
}
.oc-logbox::-webkit-scrollbar { width: 8px; height: 8px; }
.oc-logbox::-webkit-scrollbar-thumb { background: rgba(255, 255, 255, .18); border-radius: 8px; }

/* ---------------- 更新 ---------------- */
.oc-ver-line { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; font-size: 13.5px; }
.oc-ver-line b { font-size: 15px; font-weight: 650; letter-spacing: .2px; font-variant-numeric: tabular-nums; }
.oc-note { font-size: 12.5px; color: var(--oc-text-2); line-height: 1.8; }
.oc-note + .oc-note { margin-top: 2px; }
.oc-url-list { margin-top: 2px; font-size: 12px; color: var(--oc-text-3); line-height: 1.8; word-break: break-all; font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }

/* ---------------- 加载 / 提示 ---------------- */
.oc-loading { padding: 46px 0; text-align: center; color: var(--oc-text-2); font-size: 13px; }
.oc-spinner {
  width: 22px; height: 22px; margin: 0 auto 10px; border-radius: 50%;
  border: 2.5px solid var(--oc-sep); border-top-color: var(--oc-accent);
  animation: oc-spin .8s linear infinite;
}
@keyframes oc-spin { to { transform: rotate(360deg); } }
@media (prefers-reduced-motion: reduce) {
  .oucnl-app * { transition: none !important; animation: none !important; }
}

.oc-toast {
  position: fixed; left: 50%; bottom: 28px; z-index: 99999;
  transform: translate(-50%, 14px); opacity: 0; pointer-events: none;
  display: inline-flex; align-items: center; gap: 8px;
  max-width: 82vw; padding: 10px 16px; border-radius: 11px;
  background: var(--oc-toast-bg); color: var(--oc-toast-fg);
  font-size: 13px; font-weight: 500; line-height: 1.5;
  box-shadow: 0 12px 32px rgba(0, 0, 0, .28);
  transition: opacity .22s, transform .22s;
}
.oc-toast.is-show { opacity: 1; transform: translate(-50%, 0); }
.oc-toast.is-err { background: #b3261e; color: #fff; }
.oc-toast svg { width: 15px; height: 15px; flex: none; }

/* ---------------- 响应式 ---------------- */
@media (max-width: 1020px) {
  .oc-col-7, .oc-col-5 { grid-column: span 12; }
}
@media (max-width: 720px) {
  .oucnl-app { padding: 16px 14px 8px; border-radius: 14px; }
  .oc-title { font-size: 17.5px; }
  .oc-tabs { width: 100%; overflow-x: auto; -webkit-overflow-scrolling: touch; }
  .oc-tab { flex: 1 0 auto; text-align: center; }
  .oc-row { flex-direction: column; gap: 8px; }
  .oc-row-ctrl { max-width: 100%; width: 100%; }
  .oc-row-ctrl .oc-input, .oc-row-ctrl .oc-select { width: 100%; }
  .oc-footbar { margin: 14px -14px 0; padding: 10px 14px 12px; border-radius: 0 0 14px 14px; }
  .oc-foot-actions { width: 100%; }
  .oc-foot-actions .oc-btn { flex: 1 1 0; }
  .oc-w-xs, .oc-w-sm, .oc-w-md, .oc-w-lg { width: 100%; }
}
APPCSS_EOF

cat > /www/luci-static/resources/ouc-netlogin/app.js <<'APPJS_EOF'
/* ============================================================
 * OUC-NetLogin · LuCI 自定义界面（Vanilla JS，无外部依赖）
 * 接口约定：
 *   GET  <BASE>/config        读取配置（JSON）
 *   POST <BASE>/save          保存配置（form 字段 data=<JSON>）
 *   GET  <BASE>/run           手动登录
 *   GET  <BASE>/logdata       读取日志文本
 *   GET  <BASE>/status        读取服务状态文本
 *   GET  <BASE>/clearlog      清空日志
 *   GET  <BASE>/checkupdate   检查更新
 *   GET  <BASE>/doupdate      开始更新
 *   GET  <BASE>/updatestatus  更新进度
 * ============================================================ */
(function () {
  'use strict';

  var root = document.getElementById('oucnl-app');
  if (!root) return;

  var BASE = String(window.OUCNL_BASE || '/api').replace(/\/+$/, '');
  var THEME_KEY = 'oucnl-theme';

  /* ---------------- 图标（内联 SVG） ---------------- */
  var S = function (path) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + path + '</svg>';
  };
  var ICON = {
    logo: S('<path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><circle cx="12" cy="20" r="1.2" fill="currentColor" stroke="none"/>'),
    info: S('<circle cx="12" cy="12" r="9"/><path d="M12 16v-4"/><path d="M12 8h.01"/>'),
    bolt: S('<path d="M13 2 4 14h6l-1 8 9-12h-6l1-8z"/>'),
    sliders: S('<path d="M4 21v-7"/><path d="M4 10V3"/><path d="M12 21v-9"/><path d="M12 8V3"/><path d="M20 21v-5"/><path d="M20 12V3"/><path d="M1 14h6"/><path d="M9 8h6"/><path d="M17 16h6"/>'),
    users: S('<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>'),
    clock: S('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    radar: S('<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>'),
    key: S('<circle cx="7.5" cy="15.5" r="4.5"/><path d="m10.7 12.3 9.8-9.8"/><path d="m17 6 3 3"/><path d="m14 9 2.5 2.5"/>'),
    terminal: S('<path d="m4 17 6-5-6-5"/><path d="M12 19h8"/>'),
    tag: S('<path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><circle cx="7" cy="7" r="1.2" fill="currentColor" stroke="none"/>'),
    refresh: S('<path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/>'),
    trash: S('<path d="M3 6h18"/><path d="M8 6V4a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6"/><path d="M14 11v6"/>'),
    plus: S('<path d="M12 5v14"/><path d="M5 12h14"/>'),
    sun: S('<circle cx="12" cy="12" r="4"/><path d="M12 2v2"/><path d="M12 20v2"/><path d="m4.93 4.93 1.41 1.41"/><path d="m17.66 17.66 1.41 1.41"/><path d="M2 12h2"/><path d="M20 12h2"/><path d="m6.34 17.66-1.41 1.41"/><path d="m19.07 4.93-1.41 1.41"/>'),
    moon: S('<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>'),
    check: S('<path d="M20 6 9 17l-5-5"/>'),
    download: S('<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m7 10 5 5 5-5"/><path d="M12 15V3"/>'),
    warn: S('<path d="m10.29 3.86-8.18 14.14A2 2 0 0 0 3.82 21h16.36a2 2 0 0 0 1.71-3l-8.18-14.14a2 2 0 0 0-3.42 0z"/><path d="M12 9v4"/><path d="M12 17h.01"/>')
  };

  /* ---------------- 常量 ---------------- */
  var TABS = [
    { id: 'basic', label: '基本设置' },
    { id: 'auto', label: '自动登录与掉线检测' },
    { id: 'log', label: '登录日志' },
    { id: 'update', label: '检查更新' }
  ];

  var TITLES = {
    basic: { title: '中国海洋大学校园网自动登录（OUC-NetLogin）', sub: '多个校园网账号可分别绑定不同接口同时在线，进行单线多拨/多线多拨，从而实现多 WAN 聚合叠加带宽。' },
    auto: { title: '自动登录与掉线检测', sub: '配置登录重试、定时登录、定时重启等策略。' },
    log: { title: '登录日志', sub: '' },
    update: { title: '检查更新', sub: '' }
  };

  var GLOBAL_KEYS = ['enabled', 'boot_delay', 'ssl_skip', 'bind_target', 'auto_enabled', 'retry_count', 'retry_interval', 'periodic_enabled', 'periodic_interval', 'mwan3_enabled', 'mwan3_delay', 'reboot_enabled', 'reboot_cycle', 'reboot_weekday', 'reboot_day', 'reboot_time'];
  var GLOBAL_DEFAULTS = { enabled: '0', boot_delay: '30', ssl_skip: '0', bind_target: 'auto', auto_enabled: '1', retry_count: '10', retry_interval: '5', periodic_enabled: '0', periodic_interval: '120', mwan3_enabled: '0', mwan3_delay: '50', reboot_enabled: '0', reboot_cycle: 'daily', reboot_weekday: '1', reboot_day: '1', reboot_time: '05:10' };
  var RO_DEFAULTS = { portal: 'https://xha.ouc.edu.cn:802', jsversion: '4.1', terminal_type: '1', login_method: '1', lang: 'zh-cn' };
  var DEP_KEYS = ['auto_enabled', 'periodic_enabled', 'mwan3_enabled', 'reboot_enabled', 'reboot_cycle'];
  var BIND_TARGETS = [['auto', '自动（推荐）'], ['device', '仅按网口名绑定'], ['ip', '仅按源 IP 绑定']];
  var BIND_MODES = [['iface', '接口 IP + 接口 MAC（推荐）'], ['iponly', '接口 IP，MAC 留空'], ['zero', '接口 IP，MAC 填 0'], ['custom', '自定义 IP / MAC']];
  var REBOOT_CYCLES = [['daily', '每天'], ['weekly', '每周'], ['monthly', '每月']];
  var WEEKDAYS = [['0', '周日'], ['1', '周一'], ['2', '周二'], ['3', '周三'], ['4', '周四'], ['5', '周五'], ['6', '周六']];

  /* ---------------- 状态 ---------------- */
  var state = {
    tab: 'basic',
    draft: null,
    savedEnabled: false,
    version: '0.0.0',
    urls: [],
    dirty: false,
    saving: false,
    uidSeed: 1,
    loginBusy: false,
    loginMsg: { text: '', cls: '' },
    upd: { msg: '', cls: '', checking: false, updating: false, hasNew: false, newVer: '' },
    logTimers: [],
    pollTimer: null,
    toastTimer: null
  };

  /* ---------------- 基础工具 ---------------- */
  function esc(s) {
    return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }
  function toArray(v) {
    if (Array.isArray(v)) return v;
    if (v && typeof v === 'object') {
      var out = [];
      Object.keys(v).forEach(function (k) {
        var item = v[k];
        if (item && typeof item === 'object') out.push(item);
      });
      return out;
    }
    return [];
  }
  function findAcc(uid) {
    if (!state.draft) return null;
    for (var i = 0; i < state.draft.accounts.length; i++) {
      if (String(state.draft.accounts[i]._uid) === String(uid)) return state.draft.accounts[i];
    }
    return null;
  }
  function setDisabled(id, flag) {
    var el = document.getElementById(id);
    if (el) el.disabled = !!flag;
  }
  function toast(text, isErr) {
    var el = document.getElementById('oc-toast');
    if (!el) return;
    el.className = 'oc-toast is-show' + (isErr ? ' is-err' : '');
    el.innerHTML = (isErr ? ICON.warn : ICON.check) + '<span>' + esc(text) + '</span>';
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(function () {
      var cur = document.getElementById('oc-toast');
      if (cur) cur.className = 'oc-toast' + (isErr ? ' is-err' : '');
    }, 2800);
  }

  /* ---------------- 网络请求 ---------------- */
  function apiGet(path) {
    return fetch(BASE + '/' + path + '?_=' + Date.now(), { credentials: 'same-origin', cache: 'no-store' }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.text();
    });
  }
  function apiPost(path, body) {
    return fetch(BASE + '/' + path, {
      method: 'POST',
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8' },
      body: 'data=' + encodeURIComponent(JSON.stringify(body))
    }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.text();
    });
  }

  /* ---------------- 主题 ---------------- */
  function getTheme() {
    try {
      var t = localStorage.getItem(THEME_KEY);
      if (t === 'light' || t === 'dark') return t;
    } catch (e) {}
    try {
      if (window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches) return 'dark';
    } catch (e) {}
    return 'light';
  }
  function applyTheme(theme) {
    root.setAttribute('data-theme', theme);
    try { document.documentElement.setAttribute('data-oucnl-theme', theme); } catch (e) {}
  }
  function toggleTheme() {
    var cur = root.getAttribute('data-theme') === 'dark' ? 'dark' : 'light';
    var next = cur === 'dark' ? 'light' : 'dark';
    applyTheme(next);
    try { localStorage.setItem(THEME_KEY, next); } catch (e) {}
    var btn = document.getElementById('oc-theme-btn');
    if (btn) {
      btn.innerHTML = next === 'dark' ? ICON.sun : ICON.moon;
      btn.title = next === 'dark' ? '切换到浅色主题' : '切换到深色主题';
    }
  }

  /* ---------------- 配置读写 ---------------- */
  function normalizeConfig(cfg) {
    cfg = cfg || {};
    var g = cfg.global || {};
    var d = { ro: {} };
    GLOBAL_KEYS.forEach(function (k) {
      var v = g[k];
      if (v === undefined || v === null || v === '') v = GLOBAL_DEFAULTS[k];
      d[k] = String(v);
    });
    if (cfg.enabled !== undefined && cfg.enabled !== null) {
      d.enabled = (cfg.enabled === true || String(cfg.enabled) === '1') ? '1' : '0';
    }
    Object.keys(RO_DEFAULTS).forEach(function (k) {
      var v = g[k];
      d.ro[k] = (v === undefined || v === null || v === '') ? RO_DEFAULTS[k] : String(v);
    });
    d.interfaces = toArray(cfg.interfaces).map(function (it) {
      return { name: String(it.name || ''), dev: it.dev ? String(it.dev) : '' };
    }).filter(function (it) { return !!it.name; });
    d.urls = toArray(cfg.urls).map(function (u) { return String(u); });
    d.version = cfg.version ? String(cfg.version) : '0.0.0';
    d.accounts = toArray(cfg.accounts).map(function (a) {
      var en = a.enabled;
      return {
        _uid: state.uidSeed++,
        id: a.id || null,
        enabled: (en === '0' || en === 0 || en === false) ? '0' : '1',
        interface: a.interface ? String(a.interface) : '',
        username: a.username ? String(a.username) : '',
        password: a.password ? String(a.password) : '',
        bind_mode: a.bind_mode ? String(a.bind_mode) : 'iface',
        custom_ip: a.custom_ip ? String(a.custom_ip) : '',
        custom_mac: a.custom_mac ? String(a.custom_mac) : ''
      };
    });
    return d;
  }
  function applyConfig(cfg) {
    state.draft = normalizeConfig(cfg);
    state.savedEnabled = state.draft.enabled === '1';
    state.version = state.draft.version;
    state.urls = state.draft.urls;
    state.dirty = false;
  }
  function loadConfig() {
    return apiGet('config').then(function (text) {
      var cfg;
      try { cfg = JSON.parse(text); } catch (e) { throw new Error('返回数据格式异常'); }
      if (cfg && cfg.ok === false && cfg.error) throw new Error(cfg.error);
      applyConfig(cfg);
      render();
      if (state.tab === 'log') {
        refreshLog();
        refreshStatus();
        startLogTimers();
      }
    }).catch(function (err) {
      root.innerHTML = viewHeader() + viewNav() +
        '<main class="oc-main"><div class="oc-card"><div class="oc-loading">' +
        '<div style="color:var(--oc-danger);font-weight:600;margin-bottom:10px">加载配置失败：' + esc(err && err.message ? err.message : '请求出错') + '</div>' +
        '<button type="button" class="oc-btn oc-btn-ghost" data-act="reload">' + ICON.refresh + '重新加载</button>' +
        '</div></div></main><div class="oc-toast" id="oc-toast" role="status"></div>';
    });
  }
  function buildPayload(apply) {
    var d = state.draft;
    var out = {};
    GLOBAL_KEYS.forEach(function (k) { out[k] = String(d[k]); });
    out.apply = !!apply;
    out.accounts = d.accounts.map(function (a) {
      return {
        id: a.id || null,
        enabled: a.enabled === '1' ? '1' : '0',
        interface: a.interface || '',
        username: a.username || '',
        password: a.password || '',
        bind_mode: a.bind_mode || 'iface',
        custom_ip: a.custom_ip || '',
        custom_mac: a.custom_mac || ''
      };
    });
    return out;
  }

  /* ---------------- 渲染：公共部分 ---------------- */
  function viewHeader() {
    var t = TITLES[state.tab] || TITLES.basic;
    var isDark = root.getAttribute('data-theme') === 'dark';
    return '<header class="oc-head">' +
      '<div class="oc-brand">' +
        '<div class="oc-logo" role="img" aria-label="中国海洋大学"></div>' +
        '<div>' +
          '<div class="oc-title">' + esc(t.title) + '</div>' +
          (t.sub ? '<p class="oc-sub">' + esc(t.sub) + '</p>' : '') +
        '</div>' +
      '</div>' +
      '<div class="oc-head-tools">' +
        '<button type="button" class="oc-iconbtn" id="oc-theme-btn" title="' + (isDark ? '切换到浅色主题' : '切换到深色主题') + '" aria-label="切换主题">' + (isDark ? ICON.sun : ICON.moon) + '</button>' +
      '</div>' +
    '</header>';
  }
  function viewNav() {
    var tabs = TABS.map(function (t) {
      return '<button type="button" role="tab" aria-selected="' + (state.tab === t.id ? 'true' : 'false') + '" class="oc-tab' + (state.tab === t.id ? ' is-active' : '') + '" data-tab="' + t.id + '">' + esc(t.label) + '</button>';
    }).join('');
    return '<nav class="oc-nav"><div class="oc-tabs" role="tablist">' + tabs + '</div></nav>';
  }
  function viewFoot() {
    return '<footer class="oc-footbar">' +
      '<div class="oc-foot-status' + (state.dirty ? ' is-dirty' : '') + '" id="oc-foot-status"><span class="oc-dot"></span><span id="oc-foot-text">' + (state.dirty ? '有未保存的修改' : '') + '</span></div>' +
      '<div class="oc-foot-actions">' +
        '<button type="button" class="oc-btn oc-btn-quiet" id="oc-reset">复位</button>' +
        '<button type="button" class="oc-btn oc-btn-ghost" id="oc-save-only">保存</button>' +
        '<button type="button" class="oc-btn oc-btn-primary" id="oc-save">' + ICON.check + '保存并应用</button>' +
      '</div>' +
    '</footer>';
  }
  function swHtml(key, checked) {
    return '<label class="oc-switch"><input type="checkbox" data-key="' + key + '"' + (checked ? ' checked' : '') + '><span class="oc-track"></span><span class="oc-knob"></span></label>';
  }
  function selectHtml(key, value, options, cls) {
    var opts = options.map(function (o) {
      return '<option value="' + esc(o[0]) + '"' + (String(value) === o[0] ? ' selected' : '') + '>' + esc(o[1]) + '</option>';
    }).join('');
    return '<select class="oc-select' + (cls ? ' ' + cls : '') + '" data-key="' + key + '">' + opts + '</select>';
  }
  function rowHtml(label, desc, ctrl, showExpr) {
    return '<div class="oc-row"' + (showExpr ? ' data-show="' + showExpr + '"' : '') + '>' +
      '<div class="oc-row-info">' +
        '<div class="oc-row-label">' + esc(label) + '</div>' +
        (desc ? '<div class="oc-row-desc">' + esc(desc) + '</div>' : '') +
      '</div>' +
      '<div class="oc-row-ctrl">' + ctrl + '</div>' +
    '</div>';
  }
  function roRow(label, value, cls) {
    return '<div class="oc-row"><div class="oc-row-info"><div class="oc-row-label">' + esc(label) + '</div></div>' +
      '<div class="oc-row-ctrl"><input class="oc-input ' + cls + '" type="text" readonly value="' + esc(value) + '"></div></div>';
  }

  /* ---------------- 渲染：基本设置 ---------------- */
  function accountRowHtml(a) {
    var d = state.draft;
    var opts = '<option value="">-- 请选择 --</option>';
    var seen = {};
    d.interfaces.forEach(function (it) {
      seen[it.name] = true;
      var label = it.name + (it.dev ? '（' + it.dev + '）' : '');
      opts += '<option value="' + esc(it.name) + '"' + (a.interface === it.name ? ' selected' : '') + '>' + esc(label) + '</option>';
    });
    if (a.interface && !seen[a.interface]) {
      opts += '<option value="' + esc(a.interface) + '" selected>' + esc(a.interface) + '</option>';
    }
    var bm = BIND_MODES.map(function (m) {
      return '<option value="' + m[0] + '"' + (a.bind_mode === m[0] ? ' selected' : '') + '>' + esc(m[1]) + '</option>';
    }).join('');
    var isCustom = a.bind_mode === 'custom';
    var dis = isCustom ? '' : ' disabled';
    return '<tr data-row="' + a._uid + '">' +
      '<td class="oc-col-check oc-td-check"><label class="oc-switch"><input type="checkbox" data-acc="' + a._uid + '" data-field="enabled"' + (a.enabled === '1' ? ' checked' : '') + '><span class="oc-track"></span><span class="oc-knob"></span></label></td>' +
      '<td><select class="oc-select" data-acc="' + a._uid + '" data-field="interface">' + opts + '</select></td>' +
      '<td><input class="oc-input" type="text" autocomplete="off" data-acc="' + a._uid + '" data-field="username" value="' + esc(a.username) + '"></td>' +
      '<td><input class="oc-input" type="password" autocomplete="new-password" data-acc="' + a._uid + '" data-field="password" value="' + esc(a.password) + '"></td>' +
      '<td><select class="oc-select" data-acc="' + a._uid + '" data-field="bind_mode">' + bm + '</select></td>' +
      '<td><input class="oc-input" type="text" autocomplete="off" placeholder="一般无需填写" data-acc="' + a._uid + '" data-field="custom_ip" value="' + esc(a.custom_ip) + '"' + dis + '></td>' +
      '<td><input class="oc-input" type="text" autocomplete="off" placeholder="一般无需填写" data-acc="' + a._uid + '" data-field="custom_mac" value="' + esc(a.custom_mac) + '"' + dis + '></td>' +
      '<td class="oc-col-del oc-td-del"><button type="button" class="oc-btn oc-btn-danger-quiet oc-btn-sm" data-act="del-acc" data-uid="' + a._uid + '">删除</button></td>' +
    '</tr>';
  }
  function viewAccountsTable() {
    var d = state.draft;
    var head = '<thead><tr>' +
      '<th class="oc-col-check">启用</th><th>绑定接口</th><th>学号/账号</th><th>密码</th><th>绑定模式</th><th>自定义 IP</th><th>自定义 MAC</th><th class="oc-col-del"></th>' +
    '</tr></thead>';
    var body = d.accounts.map(accountRowHtml).join('');
    return '<div class="oc-table-wrap"><table class="oc-table">' + head + '<tbody>' + body + '</tbody></table></div>' +
      '<div class="oc-table-actions">' +
        '<button type="button" class="oc-btn oc-btn-primary oc-btn-sm" data-act="add-acc">' + ICON.plus + '添加</button>' +
      '</div>';
  }
  function viewBasic() {
    var d = state.draft;
    var loginDisabled = !(state.savedEnabled && !state.loginBusy);
    return '<div class="oc-grid">' +
      '<section class="oc-col-7 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.info + '说明</div></div>' +
        '<div class="oc-card-body oc-intro">' +
          '<b>1. 本插件支持中国海洋大学校园网多接口、多账号同时登录。</b><br>' +
          '<b>2. 主要为<span class="oc-cap-red">【西海岸校区】</span>设计，<span class="oc-cap-green">【崂山校区】</span>可用 PPPoE 拨号登录，无需使用本插件；<span class="oc-cap-blue">【浮山/鱼山校区】</span>未测试。</b><br>' +
          '<b>3. 建议在多 WAN 环境下为每个接口都填写校园网账号及密码，以实现多 WAN 聚合带宽叠加。</b><br>' +
          '<b>4. 校园网使用时请关闭「网络 - DHCP/DNS - 重绑定保护」。</b><br>' +
          '<b>5. 校园网相关网址（点击直接打开）：</b><br>' +
          '<span class="oc-links"><a href="https://xha.ouc.edu.cn" target="_blank" rel="noopener noreferrer">西海岸校区上网登录页</a>（xha.ouc.edu.cn）　·　<a href="https://wljf.ouc.edu.cn" target="_blank" rel="noopener noreferrer">校园网用户自助服务系统</a>（wljf.ouc.edu.cn）</span>' +
          '<hr class="oc-hr">' +
          '<span class="oc-meta">版本：v' + esc(d.version) + '　·　项目地址：<a href="https://github.com/jiange6666/OUC_Network" target="_blank" rel="noopener noreferrer">https://github.com/jiange6666/OUC_Network</a></span>' +
        '</div>' +
      '</section>' +

      '<section class="oc-col-5 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.bolt + '手动登录</div></div>' +
        '<div class="oc-card-body">' +
          '<button type="button" class="oc-btn oc-btn-primary oc-btn-lg oc-btn-block" id="oc-login-btn"' + (loginDisabled ? ' disabled' : '') + '>' + ICON.bolt + '立即登录</button>' +
          '<p class="oc-msg ' + esc(state.loginMsg.cls) + '" id="oc-login-msg">' + esc(state.loginMsg.text) + '</p>' +
          (!state.savedEnabled ? '<div class="oc-alert-danger">插件未启用：自动登录、手动登录等全部功能均已停用。请先勾选「启用插件」并保存应用。</div>' : '') +
          '<p class="oc-card-desc" style="margin-top:12px;margin-bottom:2px">立即登录会按下方账号列表执行一轮登录，结果可在「登录日志」标签页查看。</p>' +
        '</div>' +
      '</section>' +

      '<section class="oc-col-12 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.sliders + '全局配置</div></div>' +
        '<div class="oc-card-body">' +
          rowHtml('启用插件', '总开关：不勾选时，自动登录、手动登录等全部功能均不可用。', swHtml('enabled', d.enabled === '1')) +
          rowHtml('开机启动延时', '系统启动后等待网络接口就绪的时间（秒），建议 30 秒以上。', '<input class="oc-input oc-w-sm" type="number" min="0" step="1" inputmode="numeric" data-key="boot_delay" value="' + esc(d.boot_delay) + '">') +
          rowHtml('跳过 SSL 证书验证', '遇到 SSL 证书方面的报错时，勾选「跳过 SSL 证书验证」，对应 curl 的 -k 参数，用于忽略证书校验错误（如听海苑等区域需要）。', swHtml('ssl_skip', d.ssl_skip === '1')) +
          rowHtml('登录出接口方式', '自动：优先按网口名绑定（强制从该网口出包，可避免 mwan3 把包送错口），网口绑定失败时自动改用源 IP。', selectHtml('bind_target', d.bind_target, BIND_TARGETS, 'oc-w-lg')) +
        '</div>' +
      '</section>' +

      '<section class="oc-col-12 oc-card is-flush">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.users + '账号列表</div></div>' +
        '<p class="oc-card-desc">每个接口绑定一个校园网端口。绑定模式为「自定义 IP / MAC」时需额外填写右侧两列。</p>' +
        '<div class="oc-card-body">' + viewAccountsTable() + '</div>' +
      '</section>' +
    '</div>';
  }

  /* ---------------- 渲染：自动登录与掉线检测 ---------------- */
  function viewAuto() {
    var d = state.draft;
    var num = function (key, opts) {
      return '<input class="oc-input oc-w-sm" type="number" min="0" step="1" inputmode="numeric" data-key="' + key + '" value="' + esc(d[key]) + '"' + (opts && opts.placeholder ? ' placeholder="' + esc(opts.placeholder) + '"' : '') + '>';
    };
    return '<div class="oc-grid">' +
      '<section class="oc-col-12 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.clock + '自动登录</div></div>' +
        '<div class="oc-card-body">' +
          rowHtml('自动登录', '总开关：勾选后开机自动登录与定时登录才会执行；不勾选时仅可手动点击「立即登录」。', swHtml('auto_enabled', d.auto_enabled === '1')) +
          rowHtml('开机登录尝试次数', '开机后连续尝试登录的次数，全部失败才停止。', num('retry_count'), 'auto_enabled=1') +
          rowHtml('每次尝试间隔（秒）', '', num('retry_interval'), 'auto_enabled=1') +
          rowHtml('启用定时登录', '按固定间隔重新执行一次登录，部分场景下可作为兜底。', swHtml('periodic_enabled', d.periodic_enabled === '1'), 'auto_enabled=1') +
          rowHtml('定时登录间隔（分钟）', '例如 120 表示每 2 小时执行一次登录脚本，不建议设置过小。', num('periodic_interval'), 'auto_enabled=1;periodic_enabled=1') +
          rowHtml('开机重启 mwan3 服务', '正常无需开启，个别时候部分固件开机时 mwan3 时序有问题，延迟重启一次可恢复正常负载均衡。', swHtml('mwan3_enabled', d.mwan3_enabled === '1')) +
          rowHtml('重启延时', '开机后等待多少秒再重启 mwan3，默认 50 秒。', num('mwan3_delay', { placeholder: '50（秒）' }), 'mwan3_enabled=1') +
          rowHtml('定时重启路由器', '勾选后默认每天 05:10 重启；重启后会自动重新登录。', swHtml('reboot_enabled', d.reboot_enabled === '1')) +
          rowHtml('重启周期', '', selectHtml('reboot_cycle', d.reboot_cycle, REBOOT_CYCLES, 'oc-w-sm'), 'reboot_enabled=1') +
          rowHtml('星期', '', selectHtml('reboot_weekday', d.reboot_weekday, WEEKDAYS, 'oc-w-sm'), 'reboot_enabled=1;reboot_cycle=weekly') +
          rowHtml('每月几号', '', '<input class="oc-input oc-w-sm" type="number" min="1" max="28" step="1" inputmode="numeric" placeholder="1-28" data-key="reboot_day" value="' + esc(d.reboot_day) + '">', 'reboot_enabled=1;reboot_cycle=monthly') +
          rowHtml('重启时间', '24 小时制，格式为 时:分，默认 05:10。请尽量避开整点，避免大量设备同时登录。', '<input class="oc-input oc-w-sm" type="text" autocomplete="off" placeholder="05:10" data-key="reboot_time" value="' + esc(d.reboot_time) + '">', 'reboot_enabled=1') +
        '</div>' +
      '</section>' +

      '<section class="oc-col-12 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.radar + '掉线检测</div></div>' +
        '<div class="oc-card-body">' + rowHtml('功能状态', '', '<span class="oc-muted">暂不开放使用。</span>') + '</div>' +
      '</section>' +

      '<section class="oc-col-12 oc-card">' +
        '<div class="oc-card-head"><div class="oc-card-title">' + ICON.key + '登录参数</div></div>' +
        '<p class="oc-card-desc">以下参数与认证服务器匹配，保持默认即可，不可修改。</p>' +
        '<div class="oc-card-body">' +
          roRow('认证服务器地址', d.ro.portal, 'oc-w-lg') +
          roRow('jsVersion', d.ro.jsversion, 'oc-w-sm') +
          roRow('terminal_type', d.ro.terminal_type, 'oc-w-sm') +
          roRow('login_method', d.ro.login_method, 'oc-w-sm') +
          roRow('lang', d.ro.lang, 'oc-w-sm') +
        '</div>' +
      '</section>' +
    '</div>';
  }
  function updateDeps() {
    if (!state.draft) return;
    var d = state.draft;
    var rows = root.querySelectorAll('[data-show]');
    Array.prototype.forEach.call(rows, function (el) {
      var conds = el.getAttribute('data-show').split(';');
      var ok = true;
      conds.forEach(function (c) {
        if (!c) return;
        var p = c.split('=');
        if (String(d[p[0]]) !== p[1]) ok = false;
      });
      el.hidden = !ok;
    });
  }

  /* ---------------- 渲染：登录日志 ---------------- */
  function viewLog() {
    var html = '<div class="oc-grid">';
    if (!state.savedEnabled) {
      html += '<div class="oc-col-12"><div class="oc-alert-danger" style="margin-top:0">插件未启用：自动登录、手动登录等全部功能均已停用，日志已在停用时清空。</div></div>';
    }
    html += '<section class="oc-col-12 oc-card">' +
      '<div class="oc-card-head"><div class="oc-card-title">' + ICON.terminal + '操作</div></div>' +
      '<div class="oc-toolbar" style="margin-top:10px">' +
        '<button type="button" class="oc-btn oc-btn-ghost" id="oc-btn-clear">' + ICON.trash + '清空日志</button>' +
        '<button type="button" class="oc-btn oc-btn-primary" id="oc-btn-refresh">' + ICON.refresh + '刷新</button>' +
      '</div>' +
      '<p class="oc-msg" id="oc-log-status" style="margin-top:12px">正在获取状态...</p>' +
      '<pre class="oc-logbox" id="oc-logbox">加载中...</pre>' +
      '<p class="oc-card-desc" style="margin-top:10px;margin-bottom:2px">日志保存在 /var/log/ouc_autologin.log，路由器重启后自动清空；同时会写入系统日志（logger 标签 ouc-autologin）。</p>' +
    '</section></div>';
    return html;
  }
  function refreshLog() {
    apiGet('logdata').then(function (text) {
      var box = document.getElementById('oc-logbox');
      if (!box) return;
      var stick = (box.scrollTop + box.clientHeight >= box.scrollHeight - 30);
      box.textContent = text || '';
      if (stick) box.scrollTop = box.scrollHeight;
    }).catch(function () {});
  }
  function refreshStatus() {
    apiGet('status').then(function (text) {
      var el = document.getElementById('oc-log-status');
      if (el) el.textContent = text;
    }).catch(function () {});
  }
  function clearLogTimers() {
    state.logTimers.forEach(function (t) { clearInterval(t); });
    state.logTimers = [];
  }
  function startLogTimers() {
    clearLogTimers();
    state.logTimers.push(setInterval(refreshLog, 5000));
    state.logTimers.push(setInterval(refreshStatus, 10000));
  }

  /* ---------------- 渲染：检查更新 ---------------- */
  function viewUpdate() {
    var u = state.upd;
    var urlsHtml = state.urls.length
      ? state.urls.map(function (u2) { return esc(u2); }).join('<br>')
      : '未找到 /usr/lib/ouc_autologin/update.urls，请重新运行安装脚本。';
    return '<div class="oc-grid"><section class="oc-col-12 oc-card">' +
      '<div class="oc-card-head"><div class="oc-card-title">' + ICON.tag + '版本信息</div></div>' +
      '<div class="oc-card-body">' +
        '<p class="oc-ver-line"><span>当前版本：</span><b id="oc-cur-ver">v' + esc(state.version) + '</b></p>' +
        '<div class="oc-toolbar" style="margin-top:12px">' +
          '<button type="button" class="oc-btn oc-btn-ghost" id="oc-btn-check"' + ((u.checking || u.updating) ? ' disabled' : '') + '>' + ICON.refresh + '检查更新</button>' +
          '<button type="button" class="oc-btn oc-btn-primary" id="oc-btn-update"' + ((!u.hasNew && !u.updating) ? ' disabled' : '') + '>' + ICON.download + '立即更新</button>' +
        '</div>' +
        '<p class="oc-msg ' + esc(u.cls) + '" id="oc-upd-msg">' + esc(u.msg) + '</p>' +
        '<div style="margin-top:14px;padding-top:12px;border-top:1px solid var(--oc-sep)">' +
          '<p class="oc-note">检查更新会从下方更新地址读取最新版本号，发现新版本后可一键升级。</p>' +
          '<p class="oc-note">升级前会把关键文件备份到 /tmp/ouc-backup/，新版本下载到 /root/install-OUC-NetLogin.sh 覆盖同名文件后重新安装；安装失败会自动回滚。</p>' +
          '<p class="oc-note">路由器未联网时无法检查更新。</p>' +
          '<p class="oc-note">若自动更新失败，请手动下载并覆盖 /root/install-OUC-NetLogin.sh 文件并运行进行手动更新。</p>' +
          '<p class="oc-note" style="margin-top:8px">更新源（按顺序尝试，全部失败时会提示检查网络；校园网对 GitHub 偶尔有限制）：</p>' +
          '<div class="oc-url-list">' + urlsHtml + '</div>' +
        '</div>' +
      '</div>' +
    '</section></div>';
  }
  function updShow(text, cls) {
    state.upd.msg = text;
    state.upd.cls = cls || '';
    var el = document.getElementById('oc-upd-msg');
    if (el) {
      el.textContent = text;
      el.className = 'oc-msg ' + (cls || '');
    }
  }
  function doCheck() {
    var u = state.upd;
    if (u.checking || u.updating) return;
    u.checking = true;
    setDisabled('oc-btn-check', true);
    setDisabled('oc-btn-update', true);
    updShow('正在检查更新...', '');
    apiGet('checkupdate').then(function (text) {
      u.checking = false;
      setDisabled('oc-btn-check', false);
      var p = String(text).split('|');
      if (p[0] === 'NEW') {
        u.hasNew = true;
        u.newVer = p[1];
        updShow('发现新版本 v' + p[1] + '，当前 v' + p[2], 'is-warn');
        setDisabled('oc-btn-update', false);
      } else if (p[0] === 'LATEST') {
        u.hasNew = false;
        updShow('已是最新版本 v' + p[1], 'is-ok');
      } else {
        updShow(p[1] || '检查更新失败', 'is-err');
      }
    }).catch(function () {
      u.checking = false;
      setDisabled('oc-btn-check', false);
      updShow('检查更新失败，请刷新页面重试。', 'is-err');
    });
  }
  function doUpdate() {
    var u = state.upd;
    if (u.updating) return;
    if (!window.confirm('确定立即下载并安装新版本？更新期间 LuCI 页面会短暂断开，请勿断电。')) return;
    u.updating = true;
    u.hasNew = false;
    setDisabled('oc-btn-check', true);
    setDisabled('oc-btn-update', true);
    updShow('正在下载新版本...', '');
    apiGet('doupdate').then(function (text) {
      var p = String(text).split('|');
      if (p[0] !== 'STARTED') {
        u.updating = false;
        updShow(p[1] || text, 'is-err');
        setDisabled('oc-btn-check', false);
        return;
      }
      updShow(p[1], '');
      startPoll();
    }).catch(function () {
      startPoll();
    });
  }
  function startPoll() {
    var u = state.upd;
    if (state.pollTimer) return;
    var begin = Date.now();
    state.pollTimer = setInterval(function () {
      if (Date.now() - begin > 300000) {
        clearInterval(state.pollTimer);
        state.pollTimer = null;
        u.updating = false;
        updShow('更新时间过长，请刷新页面查看当前版本。', 'is-err');
        setDisabled('oc-btn-check', false);
        return;
      }
      apiGet('updatestatus').then(function (text) {
        var p = String(text).split('|');
        if (p[0] === 'running') {
          updShow(p[1] || '正在更新...', '');
        } else if (p[0] === 'done') {
          clearInterval(state.pollTimer);
          state.pollTimer = null;
          u.updating = false;
          u.hasNew = false;
          updShow(p[1], 'is-ok');
          setDisabled('oc-btn-check', false);
          setDisabled('oc-btn-update', true);
        } else if (p[0] === 'failed') {
          clearInterval(state.pollTimer);
          state.pollTimer = null;
          u.updating = false;
          updShow(p[1], 'is-err');
          setDisabled('oc-btn-check', false);
        }
      }).catch(function () {});
    }, 2000);
  }

  /* ---------------- 主渲染 ---------------- */
  function render() {
    var html = viewHeader() + viewNav();
    if (!state.draft) {
      html += '<main class="oc-main"><div class="oc-card"><div class="oc-loading"><div class="oc-spinner"></div>正在加载配置 ...</div></div></main>';
    } else if (state.tab === 'basic') {
      html += '<main class="oc-main">' + viewBasic() + '</main>' + viewFoot();
    } else if (state.tab === 'auto') {
      html += '<main class="oc-main">' + viewAuto() + '</main>' + viewFoot();
    } else if (state.tab === 'log') {
      html += '<main class="oc-main">' + viewLog() + '</main>';
    } else if (state.tab === 'update') {
      html += '<main class="oc-main">' + viewUpdate() + '</main>';
    }
    html += '<div class="oc-toast" id="oc-toast" role="status"></div>';
    root.innerHTML = html;
    if (state.draft && state.tab === 'auto') updateDeps();
  }

  /* ---------------- 交互逻辑 ---------------- */
  function markDirty() {
    if (state.dirty) return;
    state.dirty = true;
    var st = document.getElementById('oc-foot-status');
    if (st) st.classList.add('is-dirty');
    var t = document.getElementById('oc-foot-text');
    if (t) t.textContent = '有未保存的修改';
  }

  function setTab(tab) {
    if (!TITLES[tab]) tab = 'basic';
    if (state.tab === 'log' && tab !== 'log') clearLogTimers();
    state.tab = tab;
    try { history.replaceState(null, '', '#' + tab); } catch (e) {}
    render();
    if (state.draft && tab === 'log') {
      refreshLog();
      refreshStatus();
      startLogTimers();
    }
  }

  function doLogin() {
    if (state.loginBusy || !state.savedEnabled) return;
    state.loginBusy = true;
    state.loginMsg = { text: '正在执行...', cls: '' };
    var btn = document.getElementById('oc-login-btn');
    var msg = document.getElementById('oc-login-msg');
    if (btn) btn.disabled = true;
    if (msg) { msg.textContent = state.loginMsg.text; msg.className = 'oc-msg'; }
    apiGet('run').then(function (text) {
      state.loginBusy = false;
      state.loginMsg = { text: text, cls: text.indexOf('未启用') >= 0 ? 'is-err' : 'is-ok' };
      var m = document.getElementById('oc-login-msg');
      var b = document.getElementById('oc-login-btn');
      if (m) { m.textContent = text; m.className = 'oc-msg ' + state.loginMsg.cls; }
      if (b) b.disabled = !state.savedEnabled;
    }).catch(function () {
      state.loginBusy = false;
      state.loginMsg = { text: '请求失败，请刷新页面重试。', cls: 'is-err' };
      var m = document.getElementById('oc-login-msg');
      var b = document.getElementById('oc-login-btn');
      if (m) { m.textContent = state.loginMsg.text; m.className = 'oc-msg is-err'; }
      if (b) b.disabled = !state.savedEnabled;
    });
  }

  function doSave(apply) {
    if (state.saving || !state.draft) return;
    state.saving = true;
    var b1 = document.getElementById('oc-save');
    var b2 = document.getElementById('oc-save-only');
    if (b1) b1.disabled = true;
    if (b2) b2.disabled = true;
    apiPost('save', buildPayload(apply)).then(function (text) {
      var res;
      try { res = JSON.parse(text); } catch (e) { throw new Error('返回数据解析失败'); }
      state.saving = false;
      if (!res || !res.ok) {
        if (b1) b1.disabled = false;
        if (b2) b2.disabled = false;
        toast((res && res.error) || '保存失败', true);
        return;
      }
      applyConfig(res);
      render();
      if (apply) {
        toast(state.savedEnabled ? '已保存并应用，服务已重启' : '已保存：插件未启用，相关服务与日志已停用', false);
      } else {
        toast('已保存（未应用）', false);
      }
    }).catch(function (err) {
      state.saving = false;
      if (b1) b1.disabled = false;
      if (b2) b2.disabled = false;
      toast('保存失败：' + (err && err.message ? err.message : '请求出错'), true);
    });
  }

  function doReset() {
    loadConfig().then(function () {
      toast('已复位为已保存的配置', false);
      if (state.tab === 'log') { refreshLog(); refreshStatus(); }
    });
  }

  function syncAccRow(row, acc) {
    if (!row) return;
    var custom = acc.bind_mode === 'custom';
    ['custom_ip', 'custom_mac'].forEach(function (f) {
      var el = row.querySelector('[data-field="' + f + '"]');
      if (el) el.disabled = !custom;
    });
  }

  function onFieldChange(e) {
    var t = e.target;
    if (!t || !t.getAttribute) return;
    var key = t.getAttribute('data-key');
    var uid = t.getAttribute('data-acc');
    var field = t.getAttribute('data-field');
    if (!state.draft) return;
    if (key) {
      var isCb = t.type === 'checkbox';
      state.draft[key] = isCb ? (t.checked ? '1' : '0') : t.value;
      markDirty();
      if (DEP_KEYS.indexOf(key) >= 0) updateDeps();
      return;
    }
    if (uid && field) {
      var acc = findAcc(uid);
      if (!acc) return;
      if (field === 'enabled' && t.type === 'checkbox') acc.enabled = t.checked ? '1' : '0';
      else acc[field] = t.value;
      if (field === 'bind_mode') {
        var tr = t.closest ? t.closest('tr') : null;
        syncAccRow(tr, acc);
      }
      markDirty();
    }
  }

  function onClick(e) {
    var t = e.target;
    if (!t || !t.closest) return;

    var tabBtn = t.closest('[data-tab]');
    if (tabBtn) { setTab(tabBtn.getAttribute('data-tab')); return; }

    if (t.closest('#oc-theme-btn')) { toggleTheme(); return; }
    if (t.closest('#oc-login-btn')) { doLogin(); return; }
    if (t.closest('#oc-save')) { doSave(true); return; }
    if (t.closest('#oc-save-only')) { doSave(false); return; }
    if (t.closest('#oc-reset')) { doReset(); return; }

    var act = t.closest('[data-act]');
    if (act) {
      var name = act.getAttribute('data-act');
      if (name === 'reload') { state.draft = null; render(); loadConfig(); return; }
      if (name === 'add-acc') {
        if (!state.draft) return;
        var na = { _uid: state.uidSeed++, id: null, enabled: '1', interface: '', username: '', password: '', bind_mode: 'iface', custom_ip: '', custom_mac: '' };
        state.draft.accounts.push(na);
        markDirty();
        render();
        var inp = root.querySelector('tr[data-row="' + na._uid + '"] input[data-field="username"]');
        if (inp) inp.focus();
        return;
      }
      if (name === 'del-acc') {
        if (!state.draft) return;
        var uid = act.getAttribute('data-uid');
        state.draft.accounts = state.draft.accounts.filter(function (a) { return String(a._uid) !== String(uid); });
        markDirty();
        render();
        return;
      }
    }

    if (t.closest('#oc-btn-refresh')) { refreshLog(); refreshStatus(); return; }
    if (t.closest('#oc-btn-clear')) {
      if (!window.confirm('确定清空登录日志？')) return;
      apiGet('clearlog').then(function () { refreshLog(); }).catch(function () {});
      return;
    }
    if (t.closest('#oc-btn-check')) { doCheck(); return; }
    if (t.closest('#oc-btn-update')) { doUpdate(); return; }
  }

  /* ---------------- 启动 ---------------- */
  function readTabFromHash() {
    var h = '';
    try { h = String(location.hash || '').replace(/^#/, ''); } catch (e) {}
    if (TITLES[h]) return h;
    try {
      var m = String(location.pathname || '').match(/\/(basic|auto|log|update)\/?$/);
      if (m && TITLES[m[1]]) return m[1];
    } catch (e2) {}
    return 'basic';
  }

  applyTheme(getTheme());
  state.tab = readTabFromHash();
  root.addEventListener('click', onClick);
  root.addEventListener('change', onFieldChange);
  root.addEventListener('input', onFieldChange);
  window.addEventListener('hashchange', function () {
    var t = readTabFromHash();
    if (t !== state.tab) setTab(t);
  });

  render();
  loadConfig();
})();
APPJS_EOF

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
/usr/lib/lua/luci/view/ouc_autologin/log.htm
/usr/lib/lua/luci/view/ouc_autologin/app.htm
/www/luci-static/resources/ouc-netlogin/app.css
/www/luci-static/resources/ouc-netlogin/app.js"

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
	/usr/lib/lua/luci/view/ouc_autologin/app.htm \
	/www/luci-static/resources/ouc-netlogin/app.css \
	/www/luci-static/resources/ouc-netlogin/app.js

chmod 755 /usr/sbin/ouc-autologin
chmod 755 /etc/init.d/ouc-net-autologin
chmod 755 /usr/lib/ouc_autologin/selfupdate.sh
chmod 644 /usr/lib/lua/luci/controller/ouc_autologin.lua
chmod 644 /usr/lib/lua/luci/view/ouc_autologin/app.htm
chmod 644 /www/luci-static/resources/ouc-netlogin/app.css
chmod 644 /www/luci-static/resources/ouc-netlogin/app.js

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
