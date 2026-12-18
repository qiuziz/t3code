import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';

export interface OriginalRnohAssetMapping {
  assetPath: string;
  raw: string;
}

export const ORIGINAL_RNOH_ASSET_MAPPINGS: OriginalRnohAssetMapping[] = [
  { assetPath: "__assets/dev/blueprint-ios-1024.png", raw: "t3-original/assets/d4c51fecaac2557d494f4fa30db42d56dc9b0fa7c0ee1e24aaede856f0924ac8.png" },
  { assetPath: "__assets/nightly/nightly-ios-1024.png", raw: "t3-original/assets/7e59b6394016ef83ed1e946847769e01bf36d4062c5c5af2577fd3e228285fd9.png" },
  { assetPath: "__assets/prod/black-ios-1024.png", raw: "t3-original/assets/403e874556ffbecee8d1b2b5d612a874303fac791212a261bb3bd1b71d83e78d.png" },
  { assetPath: "assets/antigravity.png", raw: "t3-original/assets/e534b8db14689f79c5c29506536cd5740256d4051ae6dbc5949842ebbdbff248.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/a6a4e51f8d766c11560863fe/package/400Regular/MaterialSymbols_400Regular.ttf", raw: "t3-original/assets/dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2.ttf" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/back-icon.png", raw: "t3-original/assets/84cf5eb3b20250f69e0e4733beb4da5f417f0682892a5ad1b5e62570753c21b1.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/back-icon-mask.png", raw: "t3-original/assets/9adb8c5efca932e2b732b293da813bd2e31952263056bce9e2517fec0f0b6a76.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/clear-icon.png", raw: "t3-original/assets/c86bb485eee687e06c500fc4234f51a6784b4530c2ae11d0c76481110bce3105.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/clear-icon@2x.png", raw: "t3-original/assets/c86bb485eee687e06c500fc4234f51a6784b4530c2ae11d0c76481110bce3105.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/clear-icon@3x.png", raw: "t3-original/assets/c86bb485eee687e06c500fc4234f51a6784b4530c2ae11d0c76481110bce3105.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/clear-icon@4x.png", raw: "t3-original/assets/c86bb485eee687e06c500fc4234f51a6784b4530c2ae11d0c76481110bce3105.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/close-icon.png", raw: "t3-original/assets/2325c53a73e54c438cbbc60dffdd8b513d471ba42e2f56713ef404b95e0ca1fc.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/close-icon@2x.png", raw: "t3-original/assets/2325c53a73e54c438cbbc60dffdd8b513d471ba42e2f56713ef404b95e0ca1fc.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/close-icon@3x.png", raw: "t3-original/assets/2325c53a73e54c438cbbc60dffdd8b513d471ba42e2f56713ef404b95e0ca1fc.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/close-icon@4x.png", raw: "t3-original/assets/2325c53a73e54c438cbbc60dffdd8b513d471ba42e2f56713ef404b95e0ca1fc.png" },
  { assetPath: "__host-proof/mobile-js-lock-v1/instances/084f91f783fa0e0199b8e468/package/lib/module/assets/search-icon.png", raw: "t3-original/assets/5d075e0c287c4f4441b5b5c8fc7ea5cd27c11bb617ecea09755955bcb1889083.png" },
  { assetPath: "assets/context-chip-icons/bot.png", raw: "t3-original/assets/b3a88890d3d191d727ab70967914fb92ddbf979c6811f94e3c810e4bcab266fe.png" },
  { assetPath: "assets/context-chip-icons/circle-dashed.png", raw: "t3-original/assets/444dd4197305826e87738d16e8f03385b562723a2c14cd5b54301ad94afe32cc.png" },
  { assetPath: "assets/context-chip-icons/film.png", raw: "t3-original/assets/05fb7d22071dc8433b99d5fc413ae9c4f651df05de35b79bf0d27ad55c11b3db.png" },
  { assetPath: "assets/context-chip-icons/git-merge.png", raw: "t3-original/assets/59559efb629602c18687612d0e5baec638755bc27806fa858ef6c44c859a17d0.png" },
  { assetPath: "assets/context-chip-icons/git-pull-request-arrow.png", raw: "t3-original/assets/dc654bc6f932be10dd4e6c38820a974d53095dbf5b3906fc186bc3cfbf6b278b.png" },
  { assetPath: "assets/context-chip-icons/git-pull-request-closed.png", raw: "t3-original/assets/7023726794e61e25869bce54094606c1d88685a81604039735785fe7aa473595.png" },
  { assetPath: "assets/context-chip-icons/git-pull-request-draft.png", raw: "t3-original/assets/c67b1983865e8e73bdf8d5174a2bfa6ca5b559b057534cd94db298c7bf57fafb.png" },
  { assetPath: "assets/context-chip-icons/image.png", raw: "t3-original/assets/40a44016391c141d7aad7a78b844c5530c59577736b4dade0f0cb9999a2a328b.png" },
  { assetPath: "assets/context-chip-icons/message-circle.png", raw: "t3-original/assets/533032b9e9b1d6c7d5c2c78b67431c76714cd6f2c0fe8d8cc69fb0052bc5d243.png" },
  { assetPath: "assets/context-chip-icons/messages-square.png", raw: "t3-original/assets/e394986f17a82bfc36a216c2dd17c6fca0119417e0cd9da4f3eaee9e36656d08.png" },
  { assetPath: "assets/context-chip-icons/mouse-pointer-click.png", raw: "t3-original/assets/1504c535c5e0758f09712a680e8a41de3a0ab0d4126ec29ad3b423f5bd9486ed.png" },
  { assetPath: "assets/context-chip-icons/server.png", raw: "t3-original/assets/f948149cf20278926653539182188a537aa378a9ffedd7705d73748e06161a3c.png" },
  { assetPath: "assets/context-chip-icons/skill.png", raw: "t3-original/assets/b99aa39530256b04e3a9b5cd8be3eee4d50c8365925bdbc8b8593f1abf9198e4.png" },
  { assetPath: "assets/context-chip-icons/terminal.png", raw: "t3-original/assets/ebb945d7cfca3177f79fb59701a18be0fd49f2b5a2deeb61cf0d081f2e39f7c9.png" },
  { assetPath: "assets/context-chip-icons/provider-claudeAgent.png", raw: "t3-original/assets/7ce7e82b95982d7cc50677a9be0d99bf98d8c5669f3a6919652a186f1dd495a8.png" },
  { assetPath: "assets/context-chip-icons/provider-codex.png", raw: "t3-original/assets/de33f0dc18e88408680c0d195b5185a092f2bd93f8febd55b5e76b341521b888.png" },
  { assetPath: "assets/context-chip-icons/provider-cursor.png", raw: "t3-original/assets/bfc7ea90eaa98dfe0dcde54bb0a109047c696ecf2402182655a0ccd8386d5712.png" },
  { assetPath: "assets/context-chip-icons/provider-fx.png", raw: "t3-original/assets/ee836a8410a9f286b0a4cf83cab02572cbbf641188cba84d1938133bc02d38a7.png" },
  { assetPath: "assets/context-chip-icons/provider-kiro.png", raw: "t3-original/assets/2a65ca7e99039d9a74e400b0ef600c19dea50a3ea07caec8f83a4558d5ae799e.png" },
  { assetPath: "assets/context-chip-icons/provider-muse.png", raw: "t3-original/assets/bdd160e5661563aaaffb56c1aa7edf5392d6e6cef549427e9d50f82e625fd882.png" },
  { assetPath: "assets/context-chip-icons/provider-opencode.png", raw: "t3-original/assets/28a4ad5ba74a96ccf9e3c8585527a4022d34722c659eebc21b667b78717818e4.png" },
  { assetPath: "assets/context-chip-icons/provider-pi.png", raw: "t3-original/assets/5daea688c1aef06c41eafde6264e835f332439d302016464f2fc82b92be7c69c.png" },
  { assetPath: "assets/file-icons/pierre_agents.png", raw: "t3-original/assets/b897b8864d809d7da5e2fdbaef1b83242a7656920e9776ad9f26d931c620e8d0.png" },
  { assetPath: "assets/file-icons/pierre_astro.png", raw: "t3-original/assets/43d8ad0a68466a54852cae9182c761ccbbb8347b3e25b3910efce1c0f910fc12.png" },
  { assetPath: "assets/file-icons/pierre_babel.png", raw: "t3-original/assets/6b4de9c91c852628748db246e9154e12dc4862b6d5aa6b0079b34fad0321f1ae.png" },
  { assetPath: "assets/file-icons/pierre_bash.png", raw: "t3-original/assets/4b3365a4a320bfef1e66a0038d57f8a6c5cb3700d9412dac6572a9641d6ec2ca.png" },
  { assetPath: "assets/file-icons/pierre_biome.png", raw: "t3-original/assets/7942d05292e722a802e28f26672c78a48e09adbcf294447c84ccb5565ad96a83.png" },
  { assetPath: "assets/file-icons/pierre_bootstrap.png", raw: "t3-original/assets/969ac7cdf7ab0efde51a1898fff122016365943cdc7acf566e8d693ac75471fc.png" },
  { assetPath: "assets/file-icons/pierre_browserslist.png", raw: "t3-original/assets/945a5f5857fedb72ae598b6eb3cb55abbef72c4343f40cef23bf13915a014b98.png" },
  { assetPath: "assets/file-icons/pierre_bun.png", raw: "t3-original/assets/941b17c86837263bb2e6c42c00013a65a28bb0edef2e2b45858f2724d6875d9d.png" },
  { assetPath: "assets/file-icons/pierre_c.png", raw: "t3-original/assets/5070ba55d2ba57c411f273b268ad7f64481c1f2dc4d7b2493e35aea5cf7c161a.png" },
  { assetPath: "assets/file-icons/pierre_claude.png", raw: "t3-original/assets/edb45984a18ce77b35bf478ff9cd2f29f23f117fd86755668a9a0f2a34148aa2.png" },
  { assetPath: "assets/file-icons/pierre_cpp.png", raw: "t3-original/assets/5070ba55d2ba57c411f273b268ad7f64481c1f2dc4d7b2493e35aea5cf7c161a.png" },
  { assetPath: "assets/file-icons/pierre_csharp.png", raw: "t3-original/assets/524744657280c0a50dd21c7cb703beb1ff51f2d32a1a9217711946b642ebf495.png" },
  { assetPath: "assets/file-icons/pierre_css.png", raw: "t3-original/assets/b19bc11ae41f6e336d3440a1666184000aaf0ddc6a6e3a211b5f9669a62b2d97.png" },
  { assetPath: "assets/file-icons/pierre_database.png", raw: "t3-original/assets/aea4b9ee9d3cd1bcd8101da6e94cad73d09e65d84f178e1ed95591886768f902.png" },
  { assetPath: "assets/file-icons/pierre_default.png", raw: "t3-original/assets/0b885d28988a82da1f50834498d92b6e2f24534588f9b148e5d94cd6edad8999.png" },
  { assetPath: "assets/file-icons/pierre_docker.png", raw: "t3-original/assets/38207aa2bd3526d67c2b4018a0c8f48a98f7df4f45cf938357a7095d3f61090b.png" },
  { assetPath: "assets/file-icons/pierre_elixir.png", raw: "t3-original/assets/19436a78c47fe48f8a30123428c6571025b7be9e57ca539459e91216466dc517.png" },
  { assetPath: "assets/file-icons/pierre_eslint.png", raw: "t3-original/assets/254f777980ad3181222193927bd5462949f13c680b47273e69f99a878c6ae365.png" },
  { assetPath: "assets/file-icons/pierre_font.png", raw: "t3-original/assets/1d0a2231589e6e926c2c102da80eaac256ed13af5ace5322768c0de10113fc41.png" },
  { assetPath: "assets/file-icons/pierre_git.png", raw: "t3-original/assets/e5880077d92fd7b482e5da41824b47819696a74311420f7ca57fb68e039b167f.png" },
  { assetPath: "assets/file-icons/pierre_go.png", raw: "t3-original/assets/badae7c6cea0bb1f8e076453407325319094c3a4f7206275f36559cfd6e038c5.png" },
  { assetPath: "assets/file-icons/pierre_graphql.png", raw: "t3-original/assets/9ab696a437fbc812e6b6e2be98969847f645c1d3cc9e25fff98bdba669392c80.png" },
  { assetPath: "assets/file-icons/pierre_html.png", raw: "t3-original/assets/7a5a0e86ace35bd7b1f0e901edd2011a46604c9b9d0c7364531bfe52f20a802c.png" },
  { assetPath: "assets/file-icons/pierre_image.png", raw: "t3-original/assets/b8e58f27f6894072b5f05414fb061302858d5674b8a852a780cba3b75ae53c3b.png" },
  { assetPath: "assets/file-icons/pierre_javascript.png", raw: "t3-original/assets/21c409a1e7a38b95634ea4c7300ee01ac14f104299d5b584532b42d2654f437f.png" },
  { assetPath: "assets/file-icons/pierre_javascript_test.png", raw: "t3-original/assets/94e29cd88903afbb28e2a555dcce16b5b0d86e5c9ea684edb6463f5eeeffbd53.png" },
  { assetPath: "assets/file-icons/pierre_json.png", raw: "t3-original/assets/27d1b800328fc50b97346870d93177677156749ecaafb543acf82bc9d18ab125.png" },
  { assetPath: "assets/file-icons/pierre_kotlin.png", raw: "t3-original/assets/d90bc890f3ca266d7da4b7f8fc65c50abab6ea6d9d91809605007e3554511f69.png" },
  { assetPath: "assets/file-icons/pierre_markdown.png", raw: "t3-original/assets/f3d19bef55dda378cfb02adde8c7e147a92a35864caa17dafb371fff698e1448.png" },
  { assetPath: "assets/file-icons/pierre_mcp.png", raw: "t3-original/assets/6e0948f8b1ef427baf57c4cc7db5c775bab9dc34d60090fa1f57a7065277e8cb.png" },
  { assetPath: "assets/file-icons/pierre_nextjs.png", raw: "t3-original/assets/94cdb15cefea1eb86428e00fab3f12a9020236c0cff6b554bc84c1e9e602a531.png" },
  { assetPath: "assets/file-icons/pierre_npm.png", raw: "t3-original/assets/00be201ad2d2e995f0fe534d0361d5998ee1190133255cc92fbdfd1c5e70bf1b.png" },
  { assetPath: "assets/file-icons/pierre_objc.png", raw: "t3-original/assets/a8d146c133181174e7ebcde0fffd9355271ec1e382151d27894f257a8f9bd871.png" },
  { assetPath: "assets/file-icons/pierre_oxc.png", raw: "t3-original/assets/83185a7853f5c71ba852f2e197b09cffa805ca2e4b37d01f369a4d14a03001f7.png" },
  { assetPath: "assets/file-icons/pierre_pnpm.png", raw: "t3-original/assets/0e9ea82bf8a3b2493f648876e8ab0a5ae648759d85c7e2c7c68342d11c1d58ed.png" },
  { assetPath: "assets/file-icons/pierre_postcss.png", raw: "t3-original/assets/0db8ca8d965cb782cde411e0fe3815d1b000c411da9258726c69714789a81652.png" },
  { assetPath: "assets/file-icons/pierre_prettier.png", raw: "t3-original/assets/272688f696a5ec84fad1863f6ff566c82b02537bb6b17793e0029277998ed0fc.png" },
  { assetPath: "assets/file-icons/pierre_python.png", raw: "t3-original/assets/2f0d783b61e072fdf16c80c2f131bf1ffa1492d73bb6426396a8c93e12575aaf.png" },
  { assetPath: "assets/file-icons/pierre_react.png", raw: "t3-original/assets/7801f6b3ce853502c7dccdac3412ea705900a2b2640a5f47d793ab1ed8637fb6.png" },
  { assetPath: "assets/file-icons/pierre_rolldown.png", raw: "t3-original/assets/5c966d77e727486b5241ba336471cb7b4ec23d788c02e83da19521b4f6b6b615.png" },
  { assetPath: "assets/file-icons/pierre_ruby.png", raw: "t3-original/assets/ee0c7bd730953c82cb1ab98d52908da80d3ebdcbe2cc552738ba6b9a3a5ffa51.png" },
  { assetPath: "assets/file-icons/pierre_rust.png", raw: "t3-original/assets/e34373c078e2c87e27997cb00910e50862fc36b2e4b76dfa88f01f724664c136.png" },
  { assetPath: "assets/file-icons/pierre_sass.png", raw: "t3-original/assets/18bf5c226632cfb5da287ab3f820d66e9c661c156b1277ddb8a29bdfceacf812.png" },
  { assetPath: "assets/file-icons/pierre_stylelint.png", raw: "t3-original/assets/f3af297e2d34a049a214b5cf9d7dea8260ad4a05747b17eaf532b43881ed5bf9.png" },
  { assetPath: "assets/file-icons/pierre_svelte.png", raw: "t3-original/assets/02dae69b601dd5caf461081feddf33cc37bc6383c62207452f486aa48b14632f.png" },
  { assetPath: "assets/file-icons/pierre_svg.png", raw: "t3-original/assets/d68ccccd239e475a4ef3f5ba8178a975e765f9fd0245769294104cd4b5af05e7.png" },
  { assetPath: "assets/file-icons/pierre_svgo.png", raw: "t3-original/assets/4a2f74b916193d86863d49dc36d951ee99d8db66c4be2b8eddab0f823298cdcf.png" },
  { assetPath: "assets/file-icons/pierre_swift.png", raw: "t3-original/assets/fc4667948ed83019f6905473a93c3a85b3241cc405e14954ad21511c87a49cb0.png" },
  { assetPath: "assets/file-icons/pierre_table.png", raw: "t3-original/assets/0120682515ba00cdb40c318081a211756500c743e9d1aa4ff7a3836f9fda9046.png" },
  { assetPath: "assets/file-icons/pierre_tailwind.png", raw: "t3-original/assets/6eccd7b3a6e411202f72c3b700e633f15525cdba9d48ebde4c94fa5e3156faa2.png" },
  { assetPath: "assets/file-icons/pierre_terraform.png", raw: "t3-original/assets/6d48b4dc7f599631663dcf029b956761f6af3884c37b644f393524fc905bf725.png" },
  { assetPath: "assets/file-icons/pierre_text.png", raw: "t3-original/assets/74d8882bb75065d1ff77263af59db8d328eb26f9079b069d4ba15e78bb2351a5.png" },
  { assetPath: "assets/file-icons/pierre_typescript.png", raw: "t3-original/assets/6383b9b307f5212628916ce8758134514ebdb891b3ebbcc6f9c6301565b53553.png" },
  { assetPath: "assets/file-icons/pierre_typescript_test.png", raw: "t3-original/assets/31af160895557b0fc65caecf903d432e96d4280837db3a371eaf6fc11002359e.png" },
  { assetPath: "assets/file-icons/pierre_video.png", raw: "t3-original/assets/a339108446bc6092c3ff2537ed197d81130e7c30dcb2fe19d8edaab7097062a6.png" },
  { assetPath: "assets/file-icons/pierre_vite.png", raw: "t3-original/assets/b80016d9c9465704ac64877ac35384fdfaf2b09320129d96ed53a1c7e21520a6.png" },
  { assetPath: "assets/file-icons/pierre_vitest.png", raw: "t3-original/assets/fbc23c9c2be2668f36064b7fc36446036bf4ae238c487bd7cbd90ae96292a96b.png" },
  { assetPath: "assets/file-icons/pierre_vscode.png", raw: "t3-original/assets/1aa309510a6ea7146283b0bd6a0291dd45b80ca7449df1a5e4a8f11a03283699.png" },
  { assetPath: "assets/file-icons/pierre_vue.png", raw: "t3-original/assets/4764f8043f7e99a77a75828b70622f3446088d76e310cc13ed04da3c41c068c8.png" },
  { assetPath: "assets/file-icons/pierre_wasm.png", raw: "t3-original/assets/ddfc4fb7034bf2a1a8ff0a3a15b625c54a7c0f2bce244bbf9cc8e632c9912745.png" },
  { assetPath: "assets/file-icons/pierre_webpack.png", raw: "t3-original/assets/e5eb7e4edc714b7382b7e89c765b653e668c4ac9c2a16b5bcb0ff418b419c8eb.png" },
  { assetPath: "assets/file-icons/pierre_yml.png", raw: "t3-original/assets/5e054a84848a19c16226df7ccd5ef46ef6f5488e098ede46629549476afeb450.png" },
  { assetPath: "assets/file-icons/pierre_zig.png", raw: "t3-original/assets/dba597d35ada2e37608ab1df067881f92b0d01cc0d88b4d43156dacbe4c3c07a.png" },
  { assetPath: "assets/file-icons/pierre_zip.png", raw: "t3-original/assets/7e1baa80ce11902842c35e3c9d3b77a4371b1e4713f5e00b2d1174c86a3645c4.png" },
  { assetPath: "assets/link-icons/azure-devops.png", raw: "t3-original/assets/caf500dd91ff5e2ca84a42a4cf9edd077a62020a703243de5692cc5bd7083d96.png" },
  { assetPath: "assets/link-icons/bitbucket.png", raw: "t3-original/assets/b3abfce00af25b86bc8694c325350264ed62e7940c5687dd175c42cbd955fdfe.png" },
  { assetPath: "assets/link-icons/cursor-origin.png", raw: "t3-original/assets/98593586495a4ab593095333a4709ebaa0462c348f28d1505ed54663399b47d7.png" },
  { assetPath: "assets/link-icons/forgejo.png", raw: "t3-original/assets/2436f31ff9b5b12608d31655a7b062c0e7565e86b5c3695c89e0018b24e67c15.png" },
  { assetPath: "assets/link-icons/gitcafe.png", raw: "t3-original/assets/82234e7f5fd7e926208ff14d6b3de2decca03dee73f55b575f0f418dbbeba77f.png" },
  { assetPath: "assets/link-icons/github.png", raw: "t3-original/assets/16aa056a35eab4bd79c42af45145e6c448461dba64a9b67a7b8ce1522afb56cd.png" },
  { assetPath: "assets/link-icons/gitlab.png", raw: "t3-original/assets/463a39f115b4801497ae0c8d5576505b8c1732227e69d8b94c3e2c9b0fb62839.png" },
  { assetPath: "assets/icons/file-diff.png", raw: "t3-original/assets/dc3ad1cb82e544c0c2dfb107df09add20eec2525b2847ab72f4d65d1c78f1b68.png" },
  { assetPath: "assets/icons/file-diff@2x.png", raw: "t3-original/assets/dc3ad1cb82e544c0c2dfb107df09add20eec2525b2847ab72f4d65d1c78f1b68.png" },
  { assetPath: "assets/icons/file-diff@3x.png", raw: "t3-original/assets/dc3ad1cb82e544c0c2dfb107df09add20eec2525b2847ab72f4d65d1c78f1b68.png" },
  { assetPath: "assets/icons/pull-request.png", raw: "t3-original/assets/06520b533566c6d472b75878f5322e743abf039e558132b07491c48458628526.png" },
  { assetPath: "assets/icons/pull-request@2x.png", raw: "t3-original/assets/06520b533566c6d472b75878f5322e743abf039e558132b07491c48458628526.png" },
  { assetPath: "assets/icons/pull-request@3x.png", raw: "t3-original/assets/06520b533566c6d472b75878f5322e743abf039e558132b07491c48458628526.png" },
  { assetPath: "assets/icons/issue.png", raw: "t3-original/assets/709b6fe0bab0cf687c647f069ea2b4ce9607dd98108d22ad975eeb2691938a5b.png" },
  { assetPath: "assets/icons/issue@2x.png", raw: "t3-original/assets/709b6fe0bab0cf687c647f069ea2b4ce9607dd98108d22ad975eeb2691938a5b.png" },
  { assetPath: "assets/icons/issue@3x.png", raw: "t3-original/assets/709b6fe0bab0cf687c647f069ea2b4ce9607dd98108d22ad975eeb2691938a5b.png" },
];

const MATERIALIZED_DIR_NAME: string = 't3-original-rnoh-assets-v1';

export function materializeOriginalRnohAssets(ability: common.UIAbilityContext): string | null {
  try {
    const root: string = ability.cacheDir + '/' + MATERIALIZED_DIR_NAME;
    const sentinel: string = root + '/.ready';
    try {
      if (fs.accessSync(sentinel)) {
        return root;
      }
    } catch (_err) {}
    fs.mkdirSync(root, true);
    for (let i: number = 0; i < ORIGINAL_RNOH_ASSET_MAPPINGS.length; i++) {
      const item: OriginalRnohAssetMapping = ORIGINAL_RNOH_ASSET_MAPPINGS[i];
      const dest: string = root + '/' + item.assetPath;
      const lastSlash: number = dest.lastIndexOf('/');
      if (lastSlash > root.length) {
        const parentDir: string = dest.substring(0, lastSlash);
        try {
          if (!fs.accessSync(parentDir)) {
            fs.mkdirSync(parentDir, true);
          }
        } catch (_dirErr) {
          fs.mkdirSync(parentDir, true);
        }
      }
      const bytes: Uint8Array = ability.resourceManager.getRawFileContentSync(item.raw);
      const file = fs.openSync(dest, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes.slice().buffer, { length: bytes.byteLength });
      } finally {
        fs.closeSync(file);
      }
    }
    const marker = fs.openSync(sentinel, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(marker.fd, 'ok');
    } finally {
      fs.closeSync(marker);
    }
    return root;
  } catch (_error) {
    return null;
  }
}
