# SoftEther VPN Client 容器實驗

此專案保存 `Joyeuse` VPN 路由閘道實驗使用的映像建置設定。目前僅供測試，尚不能作為正式雙向路由閘道。

## 映像內容

`Dockerfile` 使用固定 digest 的上游 `softethervpn/vpnclient` 映像，並安裝 `iproute2`。此次測試的上游為 SoftEther VPN Client Developer Edition 5.02 Build 5192；它不是 Stable Edition。基底映像已固定，但 `apk` 套件版本與套件庫狀態未鎖定，因此完整建置結果不保證逐位元一致。

專案不包含 VPN 帳號、密碼或 Client 設定檔。上游映像的設定 volume 可能包含認證資訊，使用後應依資料保存需求管理；臨時測試結束時可用 `docker rm -v` 一併移除該容器建立的匿名 volume。

## 建置

在此目錄執行：

```sh
docker build -t softether-vpnclient-experiment:local .
```

## 隔離環境驗證

Linux 主機需要 `/dev/net/tun`；以下範例使用獨立 network namespace，不連接 VPN 或其他網路。`NET_ADMIN` 讓 Client 能在該 namespace 建立 VPN 介面。

```sh
docker run -d --name vpnclient-isolated-test --network none \
  --cap-add NET_ADMIN --device /dev/net/tun \
  softether-vpnclient-experiment:local
docker exec vpnclient-isolated-test vpncmd localhost /CLIENT /CMD NicCreate lab
docker exec vpnclient-isolated-test ip -br link
docker rm -fv vpnclient-isolated-test
```

## 2026-12-09 實驗結果

- `Joyeuse` 的 IPvlan L2 測試容器使用 `192.168.2.254` 時，`igniz` 及 Windows VPN 用戶端均能 ping 容器；容器無法直接 ping IPvlan parent 所在主機。
- Client 容器使用獨立測試帳號成功連上 `Valhalla Hub`，Bridge / Router Mode 啟用；測試期間取得 VPN 位址 `192.168.30.101`。
- `mistilteinn` 的暫時主機路由經容器到 `igniz` 的 ping 成功，容器 FORWARD 計數器確認請求封包經過；回程仍走既有 `holylance` 路由。
- `igniz` 的暫時主機路由經容器到 `mistilteinn` 時 ping 逾時，容器 FORWARD 計數器未看到測試封包。原因尚未確定，不能據此宣稱 IPvlan 不支援此用途。
- 暫時容器、設定 volume、Docker 網路及兩條測試路由均已移除；測試映像保留在 `Joyeuse`。正式 VPN 路由未切換。

下一步需釐清內網進入容器的封包路徑，並驗證雙向來源 IP、回程、DHCP 租約續期、重啟復原與長時間穩定性，再評估是否投入使用。實驗時應使用已確認可用的獨立位址，避免與既有設備或 DHCP 配發衝突。

## Compose 範例與互動式設定

`compose.yaml` 使用 Docker bridge 網路與持久化 volume，供手動設定及連線測試。它在容器網路 namespace 啟用 IPv4 forwarding，並透過 `VPN_INTERFACE` 與 `VPN_ADDRESS` 設定 VPN 介面的靜態 IP；不會設定 DHCP 或兩端路由，也不會變更既有內網閘道；實驗中的 IPvlan 雙向轉送問題仍未解決。

在 Linux Docker 主機的專案目錄啟動：

```sh
docker compose up -d --build
docker compose exec vpnclient vpncmd localhost /CLIENT
```

在 `VPN Client>` 提示字元逐項輸入以下指令，將範例伺服器、Hub 及帳號替換成實際設定。`AccountPasswordSet` 不帶 `/PASSWORD`，由提示互動輸入密碼；不要把密碼填進 Compose、Dockerfile 或 shell 指令列。

```text
NicCreate lab
AccountCreate gateway /SERVER:vpn.example.com:5555 /HUB:example-hub /USERNAME:example-user /NICNAME:lab
AccountPasswordSet gateway /TYPE:standard
AccountStartupSet gateway
AccountConnect gateway
AccountStatusGet gateway
```

以 `exit` 離開 `vpncmd`。VPN Client 設定保存在 `vpnclient-data` volume；密碼雖不以原始明碼寫入 Compose，設定仍含認證相關資料，應保護 volume 及其備份。`docker compose down` 預設保留 named volume；`docker compose down -v` 會刪除它和其中設定。

範例預設未啟用 Bridge / Router Mode；如要測試路由，另需帳號權限、VPN 位址、轉送及兩端回程路由。目前自動位址設定會等待介面出現；若介面從未建立，容器仍會執行，但不會配置位址。不要直接作為正式閘道。

## 2026-12-09 Compose 觀察環境

`Joyeuse` 的 `/home/phoenix/services/softether-vpnclient` 已啟動 Docker bridge 觀察容器，使用獨立測試帳號並將設定保存在 named volume。測試帳號的 Bridge / Router Mode 工作階段已建立；容器重啟後自動重連，且 `net.ipv4.ip_forward` 為 `1`。既有 `holylance` 正式路由未切換。

VPN 介面已設定靜態位址 `192.168.30.254/24`；該位址不在查得的 DHCP 配發範圍 `.100–.200` 內。容器重建及重啟後位址與 VPN 連線均恢復，並與 `mistilteinn` 雙向 ping 成功。此環境沒有使用 DHCP，也沒有作為轉送閘道；主機重開機、雙向轉送及長時間穩定性尚未驗證。測試連線的 Server 憑證驗證目前未啟用，正式使用前須設定並驗證。設定 volume 含認證相關資料，帳號停用或移除環境時須一併處理。

## GitHub Actions 多平台映像

`main` 更新或手動執行 workflow 時，Windows self-hosted runner 使用 `valhalla-builder` 建置並推送 `fphoenix923/softether-vpn-gateway`。目標平台為 `linux/amd64`、`linux/arm64`、`linux/arm/v7`，標籤為 `latest` 與 `vYYYYMMDD.<執行編號>`，日期採臺灣時間；執行編號使用 GitHub Actions workflow 的 `run_number`，會隨每次新執行遞增，不會每日重設，重新執行同一次 run 則保留相同編號。Docker Hub 登入使用 GitHub Actions secret `DOCKERHUB_KEY`，該 secret 需授權此 repository。

`Dockerfile.multiplatform` 固定 SoftEther 官方原始碼 commit `b930bfa4cde79b63e582694a89aa0f33d0e2c2a4` 及其 submodule commit，從原始碼編譯；Alpine 版本標籤與套件來源未以 digest 鎖定。此映像與現有 `Dockerfile` 固定的上游映像來源不同，沒有自動更新 Joyeuse 的觀察容器。

Aegis 的 Git 2.56.1 已實際 clone SHA-256 格式 repository；`valhalla-builder` 已成功執行 ARM64 與 ARMv7 模擬建置步驟。候選 Dockerfile 的 amd64、ARM64 建置及 `vpnclient --help` 成功；ARMv7 使用相同來源的概念驗證也通過編譯和 `vpnclient --help`。三個平台尚未驗證實際 VPN 連線、來源 IP 或穩定性；首次 Actions checkout、Docker Hub 推送和各裝置實際執行亦待驗證。