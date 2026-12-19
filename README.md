# SiC Drive Lab · 离线更新

面向初学者的三相逆变器、电机、功率器件与电磁兼容交互实验。整包包含可直接在浏览器打开的网页及必要的开源许可。

- [Gitee 发行版](https://gitee.com/solitudetree/sic-drive-lab-updates/releases)
- [GitHub 发行版](https://github.com/bbbbenny13-cyber/sic-drive-lab-updates/releases)

下载正式版本中的 `SiC-Drive-Lab.zip` 并完整解压到新目录，双击 `index.html`。需要对拖试验时可以直接打开 `对拖电机实验室.html`。用独立目录升级可以保留原有导出文件。

每个正式版使用同一份签名清单 `latest.json`。验签采用 RSA-3072 与 SHA-256，公钥见 `public-key.pem`。请通过可信渠道核对公钥后使用。两站同版本附件内容一致。

本项目用于教学，模型结果不适用于实际保护整定或安全认证。

## 3.1.1

修正 Gitee 更新清单与附件的重定向校验。Windows 用户可手动运行 `Update-SiC-Drive-Lab.ps1 -CheckOnly` 检查正式版，使用 `-Source gitee` 或 `-Source github` 指定来源。未指定时会检查两个来源并选取已验签的最新版本。有更新时，省略 `-CheckOnly` 可安装到新的同级目录。网页本身保持离线。

清单中 payload 是 UTF-8 JSON 的 Base64 表示。用本仓库公钥对解码后的字节做 RSA PKCS#1 v1.5 SHA-256 验签，签名为 signature 的 Base64 解码值。发布包和包内文件的 SHA-256 均包含在签名内容内。
