local _, ns = ...
local locale = {}
ns.Locale = locale

locale.Languages = {
    { "enUS", "English" }, { "deDE", "Deutsch" }, { "esES", "Español (España)" },
    { "esMX", "Español (Latinoamérica)" }, { "frFR", "Français" }, { "itIT", "Italiano" },
    { "ptBR", "Português" }, { "ruRU", "Русский" }, { "koKR", "한국어" },
    { "zhCN", "简体中文" }, { "zhTW", "繁體中文" }, { "jaJP", "日本語" },
}

local supported = {}
for _, language in ipairs(locale.Languages) do supported[language[1]] = true end

function locale.IsSupported(code)
    return type(code) == "string" and supported[code] == true
end

function locale.Client()
    local code = GetLocale()
    return supported[code] and code or "enUS"
end

function locale.Current()
    return locale.selected or locale.Client()
end

local eastAsian = { koKR = true, zhCN = true, zhTW = true, jaJP = true }
function locale.Separator(code)
    return (locale.basicPunctuation or eastAsian[code or locale.Current()]) and " / " or " · "
end

function locale.Set(code, basicPunctuation)
    locale.selected = locale.IsSupported(code) and code or nil
    locale.basicPunctuation = basicPunctuation
end

function locale.Labels(entries)
    return setmetatable({}, { __index = function(_, key)
        local entry = entries[key]
        if entry then return locale.Text(entry[1], entry[2]) end
    end })
end

local strings = {}
local columns = { "deDE", "esES", "frFR", "itIT", "ptBR", "koKR", "zhCN", "zhTW", "jaJP" }

-- English is the lookup key. Russian copy stays beside its call sites.
for row in ([=[
Disabled|Aus|No|Non|No|Não|꺼짐|关|關|オフ
Enabled|Ein|Sí|Oui|Sì|Sim|켜짐|开|開|オン
On joining a new group|Beim Gruppenbeitritt|Al unirte a otro grupo|En rejoignant un groupe|Entrando in un gruppo|Ao entrar em outro grupo|새 그룹에 합류할 때|加入新队伍时|加入新隊伍時|新しいグループに参加
Cloak|Umhang|Capa|Cape|Mantello|Capa|망토|披风|披風|マント
Sword|Schwert|Espada|Épée|Spada|Espada|검|剑|劍|剣
New group|Neue Gruppe|Nuevo grupo|Nouveau groupe|Nuovo gruppo|Novo grupo|새 그룹|新队伍|新隊伍|新グループ
Previous group|Vorige Gruppe|Grupo anterior|Groupe précédent|Gruppo precedente|Grupo anterior|이전 그룹|上一队伍|上一隊伍|前のグループ
Mouse away|Maus außerhalb|Cursor fuera|Hors fenêtre|Cursore fuori|Cursor fora|마우스 밖|鼠标移开|滑鼠移出|カーソルなし
Mouse over|Maus darüber|Cursor encima|Au survol|Al passaggio|Ao passar o mouse|마우스 올림|鼠标悬停|滑鼠移入|カーソルあり
Hover over the icon for item details.|Maus über das Symbol für Gegenstandsdetails.|Pasa el cursor por el icono para ver los detalles.|Survolez l’icône pour voir les détails.|Passa sull’icona per i dettagli.|Passe o mouse no ícone para ver detalhes.|아이콘에 마우스를 올리면 상세 정보가 표시됩니다.|悬停在图标上查看物品详情。|滑鼠移到圖示上可查看物品資訊。|アイコンにカーソルを合わせると詳細を表示します。
The title and buttons appear on hover.|Titel und Tasten erscheinen bei Mauskontakt.|El título y los botones aparecen al pasar el cursor.|Le titre et les boutons apparaissent au survol.|Titolo e pulsanti appaiono al passaggio del mouse.|O título e os botões aparecem ao passar o mouse.|마우스를 올리면 제목과 버튼이 나타납니다.|悬停时显示标题和按钮。|滑鼠移入時顯示標題和按鈕。|カーソルを合わせるとタイトルとボタンを表示します。
On hover, opacity rises to at least 96%.|Bei Mauskontakt steigt die Deckkraft auf mindestens 96 %.|Al pasar el cursor, la opacidad sube al 96 % como mínimo.|Au survol, l’opacité passe à 96 % minimum.|Al passaggio del mouse l’opacità sale almeno al 96%.|Ao passar o mouse, a opacidade sobe para pelo menos 96%.|마우스를 올리면 불투명도가 최소 96%가 됩니다.|悬停时不透明度至少为 96%。|滑鼠移入時不透明度至少為 96%。|カーソルを合わせると不透明度が最低96%になります。
Already at 96% or higher. Lower opacity in Style to see the effect.|Schon bei 96 % oder mehr. Deckkraft unter Darstellung verringern.|Ya está al 96 % o más. Reduce la opacidad en Estilo.|Déjà à 96 % ou plus. Réduisez l’opacité dans Style.|Già al 96% o più. Riduci l’opacità in Stile.|Já está em 96% ou mais. Reduza a opacidade em Estilo.|이미 96% 이상입니다. 스타일에서 불투명도를 낮추세요.|已达到 96% 或更高。请在样式中降低不透明度。|已達 96% 以上。請在樣式中降低不透明度。|すでに96%以上です。スタイルで不透明度を下げてください。
The icon border shows item quality.|Der Symbolrahmen zeigt die Gegenstandsqualität.|El borde del icono indica la calidad.|Le contour de l’icône indique la qualité.|Il bordo dell’icona indica la qualità.|A borda do ícone indica a qualidade.|아이콘 테두리가 아이템 등급을 표시합니다.|图标边框显示物品品质。|圖示邊框顯示物品品質。|アイコンの枠で品質を表示します。
Prevents moving and resizing.|Verhindert Verschieben und Größenänderungen.|Impide mover y cambiar el tamaño.|Empêche le déplacement et le redimensionnement.|Blocca posizione e dimensioni.|Impede mover e redimensionar.|이동과 크기 조절을 막습니다.|禁止移动和调整大小。|禁止移動和調整大小。|移動とサイズ変更を防ぎます。
Plays when you win a roll. Click Listen to try it.|Ton bei einem Gewinn. Zum Testen auf Anhören klicken.|Suena cuando ganas una tirada. Pulsa Escuchar para probarlo.|Un son signale votre victoire. Cliquez sur Écouter pour essayer.|Suona quando vinci. Premi Ascolta per provarlo.|Toca quando você ganha. Clique em Ouvir para testar.|승리 시 소리가 납니다. 미리 듣기를 눌러 보세요.|获胜时播放音效。点击试听。|獲勝時播放音效。點擊試聽。|勝つと音が鳴ります。試聴で確認できます。
Restores both list widths and automatic height.|Setzt beide Listenbreiten zurück und aktiviert die automatische Höhe.|Restablece ambos anchos y la altura automática.|Rétablit les deux largeurs et la hauteur automatique.|Ripristina entrambe le larghezze e l’altezza automatica.|Restaura as duas larguras e a altura automática.|두 목록의 너비와 자동 높이를 복원합니다.|恢复两种列表宽度和自动高度。|還原兩種清單寬度及自動高度。|両方のリスト幅と自動高さを復元します。
History|Verlauf|Historial|Historique|Cronologia|Histórico|기록|历史|歷史|履歴
Options|Optionen|Opciones|Options|Opzioni|Opções|설정|设置|設定|設定
List settings|Listenoptionen|Ajustes de lista|Options de liste|Opzioni elenco|Opções da lista|목록 설정|列表设置|清單設定|リスト設定
Back|Zurück|Volver|Retour|Indietro|Voltar|뒤로|返回|返回|戻る
Start fresh with each group|Neue Liste pro Gruppe|Nueva lista por grupo|Nouvelle liste par groupe|Nuovo elenco per gruppo|Nova lista por grupo|그룹마다 새 목록 시작|每次组队时新建列表|每次組隊時建立新清單|グループごとに新しいリストを開始
Previous rolls stay in History.|Frühere Würfe bleiben im Verlauf.|Las tiradas anteriores se guardan en el historial.|Les jets précédents restent dans l’historique.|I tiri precedenti restano nella cronologia.|As rolagens anteriores ficam no histórico.|이전 주사위 결과는 기록에 남습니다.|之前的掷骰结果会保留在历史中。|先前的擲骰結果會保留在歷史記錄中。|以前のロールは履歴に残ります。
Hide item names|Gegenstandsnamen ausblenden|Ocultar nombres de objetos|Masquer les noms des objets|Nascondi i nomi degli oggetti|Ocultar nomes dos itens|아이템 이름 숨기기|隐藏物品名称|隱藏物品名稱|アイテム名を隠す
Background|Hintergrund|Fondo|Fond|Sfondo|Fundo|배경|背景|背景|背景
Opacity|Deckkraft|Opacidad|Opacité|Opacità|Opacidade|불투명도|不透明度|不透明度|不透明度
Border|Rand|Borde|Bordure|Bordo|Borda|테두리|边框|邊框|枠線
None|Keiner|Ninguno|Aucune|Nessuno|Nenhuma|없음|无|無|なし
Thin|Dünn|Fino|Fine|Sottile|Fina|얇게|细|細|細い
Thick|Dick|Grueso|Épaisse|Spesso|Grossa|두껍게|粗|粗|太い
Reset appearance|Ansicht zurücksetzen|Restablecer aspecto|Rétablir l’apparence|Ripristina aspetto|Restaurar aparência|모양 초기화|重置外观|重設外觀|外観をリセット
Reset size|Größe zurücksetzen|Restablecer tamaño|Rétablir la taille|Ripristina dimensioni|Restaurar tamanho|크기 초기화|重置大小|重設大小|サイズをリセット
Style|Darstellung|Estilo|Style|Stile|Estilo|스타일|样式|樣式|スタイル
Header on hover|Titel bei Mauskontakt|Título al pasar el ratón|En-tête au survol|Titolo al passaggio|Título sob o cursor|마우스 오버 시 제목 표시|悬停时显示标题栏|滑鼠移入時顯示標題列|ホバー時に見出しを表示
Darken on hover|Bei Mauskontakt abdunkeln|Oscurecer al pasar el ratón|Assombrir au survol|Scurisci al passaggio|Escurecer sob o cursor|마우스 오버 시 어둡게|悬停时加深背景|滑鼠移入時加深背景|ホバー時に暗くする
Quality color|Qualitätsfarbe|Color de calidad|Couleur de qualité|Colore qualità|Cor da qualidade|품질 색상|品质颜色|品質顏色|品質の色
Lock window|Fenster fixieren|Fijar ventana|Verrouiller|Blocca finestra|Fixar janela|창 잠금|锁定窗口|鎖定視窗|ウィンドウ固定
Win sound|Gewinnton|Sonido al ganar|Son de victoire|Suono di vittoria|Som de vitória|획득 효과음|获胜音效|獲勝音效|獲得音
Listen|Anhören|Escuchar|Écouter|Ascolta|Ouvir|미리 듣기|试听|試聽|試聴
Summary|Übersicht|Resumen|Bilan|Riepilogo|Resumo|요약|汇总|摘要|概要
No winners yet|Noch keine Gewinner|Aún no hay ganadores|Aucun gagnant pour le moment|Ancora nessun vincitore|Ainda sem vencedores|아직 당첨자 없음|暂无获胜者|暫無獲勝者|まだ獲得者はいません
Show item names|Gegenstandsnamen anzeigen|Mostrar nombres de objetos|Afficher les noms des objets|Mostra nomi degli oggetti|Mostrar nomes dos itens|아이템 이름 표시|显示物品名称|顯示物品名稱|アイテム名を表示
Wins in the last group|Gewinne der letzten Gruppe|Victorias del último grupo|Gains du dernier groupe|Vincite dell’ultimo gruppo|Vitórias do último grupo|최근 파티의 획득 내역|上个队伍的获胜记录|上個隊伍的獲勝記錄|直近のグループの獲得履歴
Wins on the latest date with rolls|Gewinne am letzten Tag mit Würfen|Victorias del último día con tiradas|Gains du dernier jour avec des jets|Vincite dell’ultimo giorno con tiri|Vitórias do último dia com rolagens|마지막 주사위 기록일의 획득 내역|最近一次掷骰当天的获胜记录|最近一次擲骰當天的獲勝記錄|最後にロールした日の獲得履歴
Active rolls|Laufende Würfe|Tiradas activas|Jets en cours|Tiri in corso|Rolagens ativas|진행 중인 주사위|正在掷骰|擲骰中|ロール中
Latest rolls|Neueste Würfe|Últimas tiradas|Derniers jets|Ultimi tiri|Últimas rolagens|최근 주사위|最近的掷骰|最近的擲骰|最新のロール
Collapse|Einklappen|Contraer|Réduire|Comprimi|Recolher|접기|收起|收合|折りたたむ
Clear|Löschen|Borrar|Effacer|Cancella|Limpar|삭제|清空|清除|消去
Cancel|Abbrechen|Cancelar|Annuler|Annulla|Cancelar|취소|取消|取消|キャンセル
Rolling...|Würfeln…|Tirando…|Jets en cours…|Tiro in corso…|Rolando…|주사위 굴리는 중...|掷骰中…|擲骰中…|ロール中…
Everyone passed|Alle haben gepasst|Todos pasaron|Tout le monde a passé|Tutti hanno passato|Todos passaram|모두 포기함|所有人都放弃了|所有人都放棄了|全員がパス
No rolls recorded|Keine Würfe aufgezeichnet|Sin tiradas registradas|Aucun jet enregistré|Nessun tiro registrato|Nenhuma rolagem registrada|기록된 주사위 없음|暂无掷骰记录|沒有擲骰記錄|ロール記録なし
winner|Gewinner|ganador|gagnant|vincitore|vencedor|획득자|获胜者|獲勝者|獲得者
Winner|Gewinner|Ganador|Gagnant|Vincitore|Vencedor|획득자|获胜者|獲勝者|獲得者
Clear all recorded rolls for this character? This cannot be undone.|Alle Würfe dieses Charakters löschen? Das lässt sich nicht rückgängig machen.|¿Borrar todas las tiradas de este personaje? La acción no se puede deshacer.|Effacer tous les jets de ce personnage ? Cette action est irréversible.|Cancellare tutti i tiri del personaggio? L’azione è irreversibile.|Apagar todas as rolagens deste personagem? Esta ação é irreversível.|이 캐릭터의 모든 주사위 기록을 삭제할까요? 되돌릴 수 없습니다.|清空此角色的所有掷骰记录？此操作无法撤销。|清除這個角色的所有擲骰記錄？此操作無法復原。|このキャラクターの全ロール記録を消去しますか？この操作は取り消せません。
History limit (days with rolls) — %d|Verlaufslimit (Tage mit Würfen) — %d|Límite del historial (días con tiradas) — %d|Limite de l’historique (jours avec des jets) — %d|Limite della cronologia (giorni con tiri) — %d|Limite do histórico (dias com rolagens) — %d|기록 보관 한도(주사위를 굴린 날 기준) — %d일|最多保留 %d 个有掷骰记录的日期。|最多保留 %d 個有擲骰記錄的日期。|履歴の保存上限（ロールがあった日）— %d日
Roll window display|Würfelfenster anzeigen|Ventana de tiradas|Affichage de la fenêtre|Finestra dei tiri|Janela de rolagens|주사위 창 표시|掷骰窗口显示|擲骰視窗顯示|ロールウィンドウの表示
Always|Immer|Siempre|Toujours|Sempre|Sempre|항상|始终|一律顯示|常に
In a group|In Gruppen|En grupo|En groupe|In gruppo|Em grupo|파티 또는 공격대|组队时|組隊時|グループ時
Active rolls only|Nur laufende Würfe|Tiradas activas|Jets en cours|Solo tiri attivi|Só rolagens ativas|진행 중에만|仅在掷骰时|僅在擲骰時|ロール中のみ
Show minimap button|Minikartenknopf anzeigen|Mostrar botón del minimapa|Afficher le bouton de la minicarte|Mostra pulsante minimappa|Mostrar botão do minimapa|미니맵 버튼 표시|显示小地图按钮|顯示小地圖按鈕|ミニマップボタンを表示
The window is hidden because you are not in a group (see /lrplus config).|Das Fenster ist außerhalb von Gruppen ausgeblendet (siehe /lrplus config).|La ventana está oculta fuera de grupo (usa /lrplus config).|La fenêtre est masquée hors groupe (voir /lrplus config).|La finestra è nascosta fuori dal gruppo (usa /lrplus config).|A janela fica oculta fora do grupo (veja /lrplus config).|그룹에 속해 있지 않아 창을 숨겼습니다 (/lrplus config).|未组队时窗口会隐藏（输入 /lrplus config）。|未組隊時會隱藏視窗（輸入 /lrplus config）。|グループ外のためウィンドウが非表示です（/lrplus config）。
Result unavailable|Ergebnis nicht verfügbar|Resultado no disponible|Résultat indisponible|Risultato non disponibile|Resultado indisponível|결과를 확인할 수 없음|结果不可用|無法取得結果|結果不明
No dungeon recorded|Kein Dungeon erfasst|Mazmorra sin registrar|Donjon non enregistré|Spedizione non registrata|Masmorra não registrada|기록된 던전 없음|未记录地下城|未記錄地城|ダンジョンの記録なし
Waiting|Wartet|En espera|En attente|In attesa|Aguardando|대기 중|等待中|等待中|待機中
Wait|Wartet|Espera|Attente|Attesa|Espera|대기|等待|等待|待機
Overlapping rolls|Überlappende Würfe|Tiradas superpuestas|Jets simultanés|Tiri sovrapposti|Rolagens simultâneas|겹치는 주사위|掷骰重叠|擲骰重疊|ロールが重複
Need|Bedarf|Necesidad|Besoin|Necessità|Necessidade|입찰|需求|需求|ニード
Greed|Gier|Codicia|Cupidité|Bramosia|Ganância|차비|贪婪|貪婪|グリード
Pass|Passen|Pasar|Passer|Passa|Passar|포기|放弃|放棄|パス
Off spec|Zweitrolle|Rol secundario|Spé secondaire|Spec secondaria|Função secundária|보조 전문화|副专精|副專精|サブ特化
Off|Zweit|Sec.|Second.|Second.|Sec.|보조|副专精|副專精|サブ
Disenchant|Entzaubern|Desencantar|Désenchanter|Disincanta|Desencantar|마력 추출|分解|分解|分解
Transmog|Transmog|Transfig.|Transmo.|Trasmog.|Transmog.|형상변환|幻化|塑形|外見
DE|Entz.|Des.|Dés.|Dis.|Des.|추출|分解|分解|分解
TM|Trans.|Trans.|Trans.|Trasm.|Trans.|형상|幻化|塑形|外見
No responses yet|Noch keine Antworten|Aún no hay respuestas|Aucune réponse|Nessuna risposta|Sem respostas ainda|아직 응답 없음|尚无人回应|尚無人回應|まだ応答なし
Waiting for roll data|Warte auf Würfeldaten|Esperando datos de tiradas|En attente des jets|In attesa dei dati dei tiri|Aguardando dados das rolagens|주사위 정보 대기 중|等待掷骰数据|等待擲骰資料|ロールデータを取得中
Players|Spieler|Jugadores|Joueurs|Giocatori|Jogadores|플레이어|玩家|玩家|プレイヤー
Unusable by this class|Für diese Klasse unbrauchbar|Esta clase no puede usarlo|Inutilisable par cette classe|Non utilizzabile da questa classe|Esta classe não pode usar|이 직업은 착용 불가|该职业无法装备|此職業無法裝備|このクラスは装備不可
Lighter armor than usual|Leichtere Rüstung als üblich|Armadura más ligera de lo habitual|Armure plus légère que d’habitude|Armatura più leggera del solito|Armadura mais leve que a habitual|보통보다 가벼운 방어구|低于常用护甲类型|低於常用護甲類型|通常より軽い防具
Demo|Demo|Demo|Démo|Demo|Demonstração|미리 보기|演示|示範|デモ
No matching rolls|Keine passenden Würfe|No hay tiradas coincidentes|Aucun jet correspondant|Nessun tiro corrispondente|Nenhuma rolagem encontrada|일치하는 주사위 없음|没有匹配的掷骰记录|沒有符合的擲骰記錄|一致するロールなし
My wins|Meine Gewinne|Mis ganancias|Mes gains|Le mie vincite|Minhas vitórias|내 획득 내역|我的获胜记录|我的獲勝記錄|自分の獲得分
No wins on this date|Keine Gewinne an diesem Tag|Sin ganancias en esta fecha|Aucun gain à cette date|Nessuna vincita in questa data|Sem vitórias nesta data|이 날짜에 획득한 아이템 없음|当天没有获胜记录|當天沒有獲勝記錄|この日の獲得記録なし
Previous|Zurück|Anterior|Précédent|Indietro|Anterior|이전|上一页|上一頁|前へ
Next|Weiter|Siguiente|Suivant|Avanti|Próximo|다음|下一页|下一頁|次へ
Search|Suchen|Buscar|Rechercher|Cerca|Buscar|검색|搜索|搜尋|検索
Need only|Nur Bedarf|Solo necesidad|Besoin seul|Solo necessità|Só necessidade|입찰만|仅需求|僅需求|ニードのみ
This run|Dieser Lauf|Esta ronda|Cette sortie|Questa run|Esta sessão|이번 공략|本次副本|本次副本|今回の記録
Minimap|Minikarte|Minimapa|Minicarte|Minimappa|Minimapa|미니맵|小地图|小地圖|ミニマップ
Won|Siege|Ganó|Gagné|Vinti|Ganhou|획득|获胜|獲勝|獲得
Gear not recorded for this roll|Ausrüstung für diesen Wurf nicht erfasst|No se guardó el equipo de esta tirada|Équipement non enregistré pour ce jet|Equipaggiamento non registrato per questo tiro|Equipamento não registrado para esta rolagem|이 주사위의 장비 기록이 없습니다|未记录此次掷骰时的装备|未記錄此次擲骰時的裝備|このロール時の装備記録はありません
Lost|Verloren|Perdió|Perdu|Perso|Perdeu|실패|未获胜|未獲勝|落選
First Need|Erster Bedarf|Primera necesidad|Premier besoin|Prima necessità|1ª necessidade|첫 입찰|首次需求|首次需求|最初のニード
Highlight the first Need until you vote.|Hebt den ersten Bedarf hervor, bis du würfelst.|Resalta la primera tirada de necesidad hasta que elijas.|Signale le premier besoin jusqu’à ton choix.|Evidenzia la prima necessità finché non scegli.|Destaca a primeira necessidade até você escolher.|선택할 때까지 첫 입찰을 강조합니다.|在你做出选择前高亮显示首次需求。|在你做出選擇前醒目顯示首次需求。|自分が選択するまで最初のニードを強調します。
Page %d|Seite %d|Página %d|Page %d|Pagina %d|Página %d|%d쪽|第 %d 页|第 %d 頁|%dページ
Drag to change height|Ziehen, um die Höhe zu ändern|Arrastra para cambiar la altura|Faites glisser pour régler la hauteur|Trascina per regolare l’altezza|Arraste para mudar a altura|드래그하여 높이 조절|拖动调整高度|拖曳調整高度|ドラッグで高さを調整
Drag to resize|Ziehen, um die Größe zu ändern|Arrastra para cambiar el tamaño|Faites glisser pour redimensionner|Trascina per ridimensionare|Arraste para redimensionar|드래그하여 크기 조절|拖动调整大小|拖曳調整大小|ドラッグでサイズを変更
Right-click for automatic height|Rechtsklick für automatische Höhe|Clic derecho para altura automática|Clic droit pour une hauteur automatique|Clic destro per l’altezza automatica|Clique direito para altura automática|우클릭하여 자동 높이 설정|右键恢复自动高度|按右鍵恢復自動高度|右クリックで高さを自動調整
Vendor|Händler|Mercader|Marchand|Mercante|Comerciante|상인|商人|商人|売却
Auction|Auktion|Subasta|Enchères|Asta|Leilão|경매|拍卖|拍賣|オークション
Disenchant (partial)|Entzaubern (teilweise)|Desencantar (parcial)|Désenchanter (partiel)|Disincanta (parziale)|Desencantar (parcial)|마력 추출 (일부)|分解（部分估价）|分解（部分估價）|分解（一部）
Loading item…|Gegenstand wird geladen…|Cargando objeto…|Chargement de l’objet…|Caricamento oggetto…|Carregando item…|아이템 불러오는 중...|正在加载物品…|正在載入物品…|アイテムを読み込み中…
Item data unavailable|Gegenstandsdaten nicht verfügbar|Datos del objeto no disponibles|Données de l’objet indisponibles|Dati dell’oggetto non disponibili|Dados do item indisponíveis|아이템 정보 없음|物品数据不可用|無法取得物品資料|アイテム情報なし
Inspecting…|Betrachte…|Inspeccionando…|Inspection…|Ispezione…|Inspecionando…|살펴보는 중...|正在观察…|正在觀察…|装備を確認中…
Player is unavailable in your group|Spieler ist in deiner Gruppe nicht verfügbar|El jugador no está disponible en tu grupo|Joueur indisponible dans votre groupe|Giocatore non disponibile nel gruppo|Jogador indisponível no grupo|그룹에서 플레이어를 찾을 수 없음|在队伍中找不到该玩家|在隊伍中找不到該玩家|グループ内にプレイヤーがいません
No equipment slot for this drop|Kein Ausrüstungsplatz für diesen Gegenstand|Este objeto no tiene ranura de equipo|Cet objet n’a pas d’emplacement d’équipement|Nessuno slot per questo oggetto|Este item não tem espaço de equipamento|이 아이템은 장착할 수 없음|此物品无法装备|此物品無法裝備|装備できないアイテムです
Cannot inspect this player right now|Spieler kann gerade nicht betrachtet werden|No se puede inspeccionar al jugador ahora|Impossible d’inspecter ce joueur pour le moment|Impossibile ispezionare il giocatore ora|Não é possível inspecionar o jogador agora|지금은 이 플레이어를 살펴볼 수 없음|现在无法观察该玩家|現在無法觀察該玩家|現在このプレイヤーを確認できません
Try again after combat|Nach dem Kampf erneut versuchen|Vuelve a intentarlo después del combate|Réessayez après le combat|Riprova dopo il combattimento|Tente novamente após o combate|전투가 끝난 후 다시 시도|战斗结束后重试|戰鬥結束後再試|戦闘終了後に再試行
No inspect response. Click to try again.|Keine Antwort. Zum Wiederholen klicken.|Sin respuesta. Haz clic para reintentar.|Aucune réponse. Cliquez pour réessayer.|Nessuna risposta. Fai clic per riprovare.|Sem resposta. Clique para tentar de novo.|살펴보기 응답 없음. 클릭하여 다시 시도.|观察无响应。点击重试。|觀察無回應。點擊重試。|応答がありません。クリックして再試行。
Inspection in progress. Try again shortly.|Betrachtung läuft. Versuche es gleich erneut.|Inspección en curso. Inténtalo en un momento.|Inspection en cours. Réessayez dans un instant.|Ispezione in corso. Riprova tra poco.|Inspeção em andamento. Tente novamente em instantes.|살펴보는 중입니다. 잠시 후 다시 시도하세요.|正在观察。请稍后重试。|正在觀察。請稍後再試。|確認中です。少し待って再試行してください。
Close the WoW Inspect window first|Schließe zuerst das WoW-Betrachtungsfenster|Cierra primero la ventana de inspección de WoW|Fermez d’abord la fenêtre d’inspection de WoW|Chiudi prima la finestra Ispeziona di WoW|Feche primeiro a janela de inspeção do WoW|먼저 WoW 살펴보기 창을 닫으세요|请先关闭游戏的观察窗口|請先關閉遊戲的觀察視窗|先に WoW の装備確認ウィンドウを閉じてください
No item data for these slots|Keine Gegenstandsdaten für diese Plätze|Sin datos de objetos para estas ranuras|Aucune donnée d’objet pour ces emplacements|Nessun dato per questi slot|Sem dados de itens para estes espaços|이 장비 칸의 아이템 정보 없음|这些栏位没有物品数据|這些欄位沒有物品資料|この装備枠のデータがありません
Several participants have this name|Mehrere Teilnehmer tragen diesen Namen|Varios participantes tienen este nombre|Plusieurs participants portent ce nom|Più partecipanti hanno questo nome|Vários participantes têm este nome|같은 이름의 참가자가 여러 명 있음|多位参与者使用此名称|多位參與者使用此名稱|同名の参加者が複数います
Inspected near the roll|Beim Würfeln betrachtet|Inspeccionado cerca de la tirada|Inspecté au moment du jet|Ispezionato al momento del tiro|Inspecionado na hora da rolagem|주사위를 굴릴 때 확인한 장비|掷骰时观察到的装备|擲骰時觀察到的裝備|ロール時に確認した装備
Equipped now|Aktuell ausgerüstet|Equipado ahora|Actuellement équipé|Equipaggiato ora|Equipado agora|현재 장비|当前装备|目前裝備|現在の装備
Item differences|Wertevergleich|Diferencias de atributos|Écarts de caractéristiques|Differenze statistiche|Diferenças de atributos|능력치 차이|属性差异|屬性差異|能力値の差
Last inspected gear|Zuletzt betrachtete Ausrüstung|Último equipo inspeccionado|Dernier équipement inspecté|Ultimo equipaggiamento ispezionato|Último equipamento inspecionado|마지막으로 확인한 장비|上次观察到的装备|上次觀察到的裝備|前回確認した装備
Equipment slot is empty|Ausrüstungsplatz ist leer|Ranura de equipo vacía|Emplacement d’équipement vide|Slot equipaggiamento vuoto|Espaço de equipamento vazio|장비 칸이 비어 있음|装备栏位为空|裝備欄位是空的|装備枠が空です
Slot %d/2 · Click to switch|Platz %d/2 · Klicken zum Wechseln|Ranura %d/2 · Clic para cambiar|Emplacement %d/2 · Cliquer pour changer|Slot %d/2 · Clic per cambiare|Espaço %d/2 · Clique para alternar|슬롯 %d/2 / 클릭하여 전환|栏位 %d/2 / 点击切换|欄位 %d/2 / 點擊切換|装備枠 %d/2 / クリックで切替
No player to compare|Kein Spieler zum Vergleichen|No hay jugador para comparar|Aucun joueur à comparer|Nessun giocatore da confrontare|Nenhum jogador para comparar|비교할 플레이어 없음|没有可比较的玩家|沒有可比較的玩家|比較できるプレイヤーがいません
Show choices next to loot rolls|Auswahl neben Beutewürfen anzeigen|Mostrar elecciones junto al botín|Afficher les choix près des jets|Mostra le scelte accanto ai tiri|Mostrar escolhas ao lado da rolagem|아이템 주사위 옆에 선택 표시|在战利品掷骰旁显示选择|在戰利品擲骰旁顯示選擇|ロールの横に選択を表示
Comparison|Vergleich|Comparación|Comparaison|Confronto|Comparação|장비 비교|装备比较|裝備比較|装備比較
Auto|Auto|Auto|Auto|Auto|Auto|자동|自动|自動|自動
Above|Oben|Arriba|Au-dessus|Sopra|Acima|위|上方|上方|上
Below|Unten|Abajo|En dessous|Sotto|Abaixo|아래|下方|下方|下
Clear History...|Verlauf löschen…|Borrar historial…|Effacer l’historique…|Cancella cronologia…|Limpar histórico…|기록 삭제...|清空历史…|清除歷史…|履歴を消去…
Left-click to open History|Linksklick: Verlauf öffnen|Clic izquierdo para abrir el historial|Clic gauche pour ouvrir l’historique|Clic sinistro per aprire la cronologia|Clique esquerdo para abrir o histórico|좌클릭으로 기록 열기|左键打开历史|左鍵開啟歷史|左クリックで履歴を開く
Right-click to open Options|Rechtsklick: Optionen öffnen|Clic derecho para abrir opciones|Clic droit pour ouvrir les options|Clic destro per aprire le opzioni|Clique direito para abrir as opções|우클릭으로 설정 열기|右键打开设置|右鍵開啟設定|右クリックで設定を開く
Open History|Verlauf öffnen|Abrir historial|Ouvrir l’historique|Apri cronologia|Abrir histórico|기록 열기|打开历史|開啟歷史|履歴を開く
Show Roll Window|Würfelfenster anzeigen|Mostrar ventana de tiradas|Afficher la fenêtre de jets|Mostra finestra dei tiri|Mostrar janela de rolagens|주사위 창 표시|显示掷骰窗口|顯示擲骰視窗|ロールウィンドウを表示
You|Du|Tú|Vous|Tu|Você|나|你|你|自分
Language|Sprache|Idioma|Langue|Lingua|Idioma|언어|语言|語言|言語
Font|Schrift|Fuente|Police|Carattere|Fonte|글꼴|字体|字型|フォント
Game language|Spielsprache|Idioma del juego|Langue du jeu|Lingua del gioco|Idioma do jogo|게임 언어|游戏语言|遊戲語言|ゲームの言語
Game font|Spielschrift|Fuente del juego|Police du jeu|Carattere del gioco|Fonte do jogo|게임 글꼴|游戏字体|遊戲字型|ゲームのフォント
Add favorite|Zu Favoriten hinzufügen|Añadir a favoritos|Ajouter aux favoris|Aggiungi ai preferiti|Adicionar aos favoritos|즐겨찾기 추가|添加到收藏|加入最愛|お気に入りに追加
Remove favorite|Aus Favoriten entfernen|Quitar de favoritos|Retirer des favoris|Rimuovi dai preferiti|Remover dos favoritos|즐겨찾기 삭제|从收藏中移除|從最愛移除|お気に入りから削除
Loot Rolls Plus: close the active loot rolls before starting the preview.|Loot Rolls Plus: Schließe aktive Würfe vor der Vorschau.|Loot Rolls Plus: cierra las tiradas activas antes de la vista previa.|Loot Rolls Plus : fermez les jets en cours avant l’aperçu.|Loot Rolls Plus: chiudi i tiri in corso prima dell’anteprima.|Loot Rolls Plus: feche as rolagens em andamento antes da prévia.|Loot Rolls Plus: 미리 보기 전에 진행 중인 주사위를 닫으세요.|Loot Rolls Plus：请结束当前掷骰后再打开预览。|Loot Rolls Plus：請結束目前的擲骰後再開啟預覽。|Loot Rolls Plus：プレビューの前に進行中のロールを閉じてください。
Loot Rolls Plus: /lrplus history opens History. /lrplus show restores the roll window.|Loot Rolls Plus: /lrplus history öffnet den Verlauf. /lrplus show blendet das Würfelfenster ein.|Loot Rolls Plus: /lrplus history abre el historial. /lrplus show restaura la ventana de tiradas.|Loot Rolls Plus : /lrplus history ouvre l’historique. /lrplus show réaffiche la fenêtre de jets.|Loot Rolls Plus: /lrplus history apre la cronologia. /lrplus show ripristina la finestra dei tiri.|Loot Rolls Plus: /lrplus history abre o histórico. /lrplus show restaura a janela.|Loot Rolls Plus: /lrplus history 기록 열기. /lrplus show 주사위 창 다시 표시.|Loot Rolls Plus：/lrplus history 打开历史，/lrplus show 恢复掷骰窗口。|Loot Rolls Plus：/lrplus history 開啟歷史，/lrplus show 恢復擲骰視窗。|Loot Rolls Plus：/lrplus history で履歴、/lrplus show でロールウィンドウを表示。
]=]):gmatch("[^\n]+") do
    local parts = {}
    for part in row:gmatch("[^|]+") do parts[#parts + 1] = part end
    local english = parts[1]
    strings[english] = {}
    for i, code in ipairs(columns) do strings[english][code] = parts[i + 1] end
end

function locale.Text(english, russian, code)
    code = code or locale.Current()
    if code == "esMX" then code = "esES" end
    local translations = strings[english]
    local text = code == "ruRU" and russian or translations and translations[code] or english
    if locale.basicPunctuation then text = text:gsub("…", "..."):gsub("·", "/"):gsub("—", "-") end
    return text
end
