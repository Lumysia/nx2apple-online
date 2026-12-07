<div align="center">

<img src="fork/icon/AppIcon.png" width="128" alt="NX2Apple Online">

# NX2Apple Online

**あなたの Switch ゲームを、Mac と iPhone で友だちと。**

[English](README.md) · [简体中文](README.zh-CN.md) · **日本語** · [한국어](README.ko.md) · [Deutsch](README.de.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Português (Brasil)](README.pt-BR.md) · [Svenska](README.sv.md)

</div>

NX2Apple Online は、あなたが持っている Switch ゲームを Mac・iPhone・iPad 用のアプリにビルドし、インターネット越しに一緒に遊べるようにします。ローカル通信で遊ぶゲームが、まるで同じ部屋にいるかのようにお互いを見つけます。アカウントは不要で、間に私たちのサーバーもありません。

中身は、オンラインプレイを加えた [NX2Apple](https://github.com/LNPANDY/NX2Apple) です。NX2Apple と並べてインストールでき、設定もそれぞれ別です。

<img src="fork/readme/play-together-ja.png" width="384" alt="一緒に遊ぶ">

## ダウンロード

[リリース](https://github.com/Lumysia/nx2apple-online/releases)からアプリをダウンロードして展開します。アプリは公証を受けていないため、初回は macOS にブロックされます。「システム設定」>「プライバシーとセキュリティ」を開き、「このまま開く」をクリックしてください（古い macOS では、アプリを右クリックして「開く」）。あとはセットアップの案内に沿って進めるだけで、アプリは自動で最新に保たれます。

必要なのは Apple シリコン搭載の Mac か Windows PC と、ご自身のゲームのダンプとキーです。Mac ならそのまま遊べて、iPhone・iPad 版もビルドできます。Windows PC は iPhone・iPad 版をビルドし、遊ぶのはそちらで。友だちと一緒にも遊べます。

## 一緒に遊ぶ

1. ゲームのページでルームを作り、リンクを友だちに送ります。
2. 友だちはリンクを開いて参加します。
3. ゲーム内でローカル通信または LAN プレイを選びます。

全員が同じゲームの同じバージョンを持っている必要があります。ルームには誰がいるかが表示され、接続が切れても自動でつながり直します。

## フレンド

フレンドには専用のタブがあります。そこでワンクリックで自分のプレイヤーを作ります。そのあと、友だちから届いた招待リンクでフレンドを追加します。誰が遊んでいるかがわかり、リストからそのままルームに参加できます。あなたのプレイヤーは端末で作られる鍵なので、登録は何も要りません。ほかの端末は短いコードで連携できます。すべての端末をなくしたときのために、一度だけ表示される 24 語の復元キーを保管してください。

## オンラインモードのあるゲーム

ローカル通信ではなく、ゲーム独自のオンラインモードを持つものもあります。これはルームの中で動きます。ルームのホストがそのルーム用の小さなゲームサーバーを動かし、ゲームのオンライン通信はそこへ送られるので、ルームの全員がゲームのオンラインモードを一緒に使えます。ルームの外では、オンラインを求めるゲームにはオンラインがありません。対応状況はゲームごとに違います。

## 他の人のコンピューターを通るもの

私たちのサーバーはありません。端末同士は、ローカルネットワークと、他の人が運営する公開サービスを通じてお互いを見つけ、すべての通信はエンドツーエンドで暗号化されています。

- **お互いを見つける仕組み**：あなたの端末は、暗号化したアドレスレコード（読めるのはフレンドか、あなたの招待リンクを持つ人だけ）を Mainline DHT（BitTorrent が使う公開ネットワーク）と 4 つの公開 Nostr リレーに公開します。これらにはあなたの IP アドレスは見えますが、あなたが誰か、フレンドが誰かはわかりません。同じ Wi-Fi 上では、毎日変わる名前を使って、端末同士が直接見つけ合うこともできます。
- **リレー**：2 台の端末が直接つながれないときは、リレーを経由します。標準では n0 の無料公開リレーです。リレーにはあなたの IP アドレスと送信量が見えますが、何を遊び、何を話しているかは見えません。`online-server.json` で自分のリレーを指定したり、リレーを使わないようにしたりできます（[方法](fork/README.md#relays)）。
- **プロキシ**：アプリはこれらの通信をプロキシ経由にしません。VPN を使っていれば、ほかの通信と同じようにこれらも VPN を通ります。
- **ルームサーバー**：ゲーム内のオンライン通信は、ルーム自身の暗号化された接続でホストに届き、私たちのサーバーには一切行きません。

## クレジット

- LNPANDY とコントリビューターによる [NX2Apple](https://github.com/LNPANDY/NX2Apple)：このアプリの土台です。どのゲームがよく動くかは [NX2Apple の互換性リスト](https://lnpandy.github.io/NX2Apple/)をご覧ください。
- seedds による [nxnative](https://github.com/seedds/nxnative)：ゲームをネイティブに動かす部分と、それが支えにしているすべて。
- [Burrow](https://github.com/Lumysia/burrow)：プレイヤー、フレンド、ルーム、そしてそれらの間の接続。n0 の [iroh](https://github.com/n0-computer/iroh) の上に作られています。
- オンライン部分の土台になった先行作品：[MJC626](https://github.com/MJC626) のオンラインパッチ、cyril94440 の seedds/nxnative#3257、RobiiAragon の [NX Port Studio](https://github.com/RobiiAragon/NX-Port-Studio)。
- kinnay の [NintendoClients](https://github.com/kinnay/NintendoClients)：ルームサーバーは、任天堂のゲームサーバーに関するこの資料をもとに書かれています。

このリポジトリが NX2Apple にどう追従しているかは [fork/README.md](fork/README.md)、オンラインプレイの仕組みは [fork/p2p.md](fork/p2p.md) にあります（どちらも英語）。

## ライセンスと法的事項

NX2Apple Online は GNU Affero General Public License バージョン 3、または（選択により）それ以降のバージョンのもとで公開されるフリーソフトウェアです。[LICENSE](LICENSE) をご覧ください。NX2Apple に由来する部分は引き続き MIT ライセンスでも利用でき、その著作権表示と許諾表示は [LICENSES/MIT-upstream.txt](LICENSES/MIT-upstream.txt) に残してあります。[Burrow](https://github.com/Lumysia/burrow) は MPL-2.0 です。

これは、すでに持っているゲームのためのツールです。ゲーム・キー・任天堂のコードは一切含まず、それらを入手する手段も提供しません。任天堂とは関係ありません。個人のバックアップに関する法律は国によって異なります。お住まいの地域の法律に従い、ゲームファイルやキーを決して共有しないでください。
