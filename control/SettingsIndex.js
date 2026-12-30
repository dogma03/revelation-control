.pragma library

// Stable routing keys are shared by the launcher and the Control window.
const topics = [
    ["modules",10,"Модули Revelation","Revelation modules","установка модули обновить зависимости откат modules update install dependencies rollback"],
    ["desktop",0,"Виджеты рабочего стола","Desktop widgets","виджет процессы монитор процессов рабочий стол процессы cpu ram process monitor processes widgets desktop мониторы раскладка перекрытие пауза displays layout pause"],
    ["ping",0,"Задержка сети","Network latency","ping пинг сеть потери network"],
    ["lifetime",0,"ASCII · Жизнь системы","ASCII · System lifetime","срок установки возраст дата загрузок время работы виджет ascii system lifetime uptime boots history widget"],
    ["appearance",1,"Внешний вид","Appearance","оформление акцент цвет тема минимализм minimalism theme accent color"],
    ["openrgb",1,"Подсветка клавиатур","Keyboard lighting","подсветка клавиатура клавиатуры клавиши цвет цвета экрана монитор яркость свет экран rgb openrgb asus tuf lamparray leobog hi75 hi 75 леобог usb bluetooth keyboard keyboards клавиатур синхронизация sync подключенные внешняя screen lighting backlight ambient калибровка каналы раскладка уведомления палитра насыщенность оттенок обоев обои calibration saturation layout notifications palette wallpaper hue"],
    ["motion",1,"Анимация панелей","Panel animations","анимации скорость затемнение панели animations speed dim effects"],
    ["font",1,"Шрифт интерфейса","Interface font","шрифты fonts"],
    ["borders",1,"Рамки окон MangoWM","Window borders","рамки рамка уголки границы окна border frame focused inactive"],
    ["wallpaper",1,"Обои","Wallpaper","обои фильтр смена фон ascii обои wallpapers background filter rotation"],
    ["palettes",1,"Кастомные палитры","Custom palettes","палитра цвета палитры palette theme colors"],
    ["shell",2,"Управление оболочкой","Shell controls","обновление установка запуск install update start shell"],
    ["safety",2,"Безопасное применение оформления","Safe appearance changes","восстановление откат настройки подтверждение бар rollback protection recovery"],
    ["archive",2,"Архив рабочего стола","Desktop archive","перенос архив резервная копия экспорт импорт обои шрифты mango tar.gz backup wallpaper export import fonts"],
    ["backup",2,"Резервная копия","Backup","копия восстановление экспорт импорт backups restore export import"],
    ["power",3,"Питание и заставка","Power and screensaver","блокировка заставка скринсейвер пауза idle lock screensaver pause"],
    ["lid",3,"Сон и блокировка при закрытии крышки","Lock and suspend on lid close","крышка крышку крышки ноутбука закрытие блокировать экран сон lid close lock laptop sleep"],
    ["forecast",3,"Прогноз заряда","Battery forecast","батарея автономность время хватит forecast remaining runtime time"],
    ["energy",3,"Расход и состояние батареи","Battery usage and health","батарея батареи аккумулятор аккумулятора износ график энергия ватты battery health energy watts chart wear"],
    ["performance",3,"Производительность","Performance","энергосбережение максимальная экономия сильная процессор яркость boost eco power maximum saving cpu quiet epp"],
    ["charge",3,"Предел заряда","Charge limit","зарядка лимит заряд порог threshold charging limit"],
    ["refresh",3,"Частота экрана","Display refresh rate","частота герц герцовка монитор экран дисплей hz refresh monitor display"],
    ["ddc",3,"Внешний монитор","External monitor","яркость контрастность дисплей вход источник ddc ddcutil ddc/ci hdmi displayport brightness contrast input source"],
    ["diagnostics",4,"Диагностика оболочки","Shell diagnostics","диагностика ошибки журналы logs diagnostics errors"],
    ["stalls",4,"Задержки оболочки","Shell stalls","фризы подвисания лаги тормоза задержки freezes lag stutter stalls"],
    ["panels",5,"Конструктор выпадающих панелей","Drop-down panel editor","панели меню питание блоки порядок содержимое редактировать панели батарея микшер календарь уведомления panels battery notifications calendar power mixer contents reorder"],
    ["bar",5,"Настройка бара","Bar settings","бар панель модули скрытие теги часы часы таймер timer clock layout modules auto hide"],
    ["ascii",6,"Эффекты ASCII","ASCII effects","аски символы эффекты ascii effects symbols"],
    ["photo",6,"Фотозаставка ASCII","ASCII photo screensaver","фотография фото изображение картинка анимация символы блокировка screensaver photo picture image lock"],
    ["emblem",6,"Знак системы","System emblem","компьютер знак машины эмблема символ входа блокировка greeter machine emblem hardware signature"],
    ["interaction",6,"ASCII · Обои и заставка","ASCII · Wallpaper and screensaver","интерактивные обои музыка звук частоты ритм часы время символы курсор переход заставка interactive audio music clock time cursor wallpaper transition"],
    ["tools",7,"Инструменты","Tools","сканер линза обзор пипетка горячие клавиши обзор окон scanner lens overview shortcuts eyedropper"],
    ["captions",7,"Субтитры в реальном времени","Live captions","субтитры перевод распознавание речи видео ютуб поверх игры звук subtitles captions speech translation audio youtube whisper"],
    ["screenshot",7,"Редактор снимков","Screenshot editor","скриншот снимок экрана обрезка размытие текст screen crop edit blur"],
    ["scrollshot",7,"Длинный снимок","Scrolling screenshot","скриншот прокрутка прокруткой склейка длинный снимок страницы панорама stitch long screenshot scroll"],
    ["touchpad",7,"Тачпад","Touchpad","тачпад трекпад мышь приёмник донгл отключать тачпад touchpad trackpad mouse receiver dongle libinput"],
    ["presentation",7,"Режим демонстрации","Presentation mode","показ трансляция экрана скрывать личное демонстрация экран discord pipewire sharing streaming privacy"],
    ["typing",7,"Раскладка клавиатуры","Keyboard layout","раскладка клавиатура исправление текста приложения keyboard layout correction typing"],
    ["terminal",7,"Команды терминала","Terminal commands","уведомления сборка терминал zsh команда компиляция notifications build shell command"],
    ["headphones",7,"Пауза при отключении наушников","Pause when headphones disconnect","музыка звук наушники пауза bluetooth pause music audio"],
    ["privacy",7,"Приватность","Privacy","микрофон камера захват запись экрана приватность mic camera sharing screen capture privacy"],
    ["rules",7,"Правила для приложений","Application rules","окна теги тег приложение раскладка монитор назначение app_id window tag output monitor mango"],
    ["workspace",7,"Восстановление окон","Restore workspace","сессия сеанс окна теги расположение рабочее пространство сохранение окон session windows restore workspace"],
    ["resources",8,"Ресурсы Revelation","Revelation resources","нагрузка память процессор процессы расход цп ram cpu memory processes usage"],
    ["tree",8,"ASCII-дерево файлов","ASCII file tree","ветви дерево файловой системы размер папки каталогов ascii tree folders files"],
    ["disk",8,"Карта диска","Disk usage map","размер диск место каталог папки файлы space directories storage folders files"],
    ["deleted",8,"Удалённые открытые файлы","Deleted open files","удаленные открытые файлы пропало место диск процесс удерживает занято скрытое deleted open files held disk space unlinked"],
    ["mousebattery",5,"Заряд мыши VXE R1 SE+","VXE R1 SE+ mouse battery","заряд мышки донгл мышь vxe mouse dongle receiver"],
    ["mouse",5,"Действия мыши на баре","Bar mouse actions","кнопки мыши прокрутка колесо мышь клики лкм пкм bar mouse buttons scroll wheel click"],
    ["shortcuts",9,"Карта горячих клавиш","Shortcut map","горячие клавиши сочетания привязки клавиатура клавиш keyboard hotkeys bindings shortcuts mangowm"],
    ["autostart",9,"Автозагрузка","Autostart","автозапуск программы вход запуск приложений login startup apps exec_once xdg"],
    ["boot",9,"Время загрузки системы","Boot time","загрузка загрузки система задержки запуск службы systemd boot time slow services"],
    ["wakeups",9,"Пробуждения процессора","CPU wakeups","пробуждения пробуждений цп процессор разряд расход батареи простой пробуждает потоки cpu idle wakeups battery drain threads"],
    ["growth",9,"Поиск утечек памяти","Memory growth","утечки рост память ОЗУ память процессов rss leaks ram memory growth"],
    ["orphans",9,"Осиротевшие пакеты","Orphaned packages","зависимости pacman arch пакеты очистка orphan dependencies cleanup"],
    ["smart",9,"Состояние SSD","SSD health","износ смарт ресурс накопителя ошибки nvme smart drive health disk"],
    ["background",9,"Фоновые приложения","Background apps","фон фоновые программы без окон расход процессы background running apps"],
    ["temperatures",9,"Температуры SSD и GPU","SSD and GPU temperatures","датчики нагрев перегрев видеокарта диск температура градусы sensors heat nvme temperature gpu ssd"],
    ["compare",9,"Сравнение энергопотребления","Compare power usage","сравнение расход батарея ватты настройки энергопотребление замер compare energy battery watts"],
    ["activity",7,"Время в приложениях","App activity","активность история времени activity time history"]
]

const searchIndex = topics.map(topic => {
    const keys = (topic[2]+" "+topic[3]+" "+topic[4]).toLowerCase().replace(/ё/g,"е")
    return {topic, keys, tokens: keys.split(" ")}
})

function find(key) { return topics.find(t => t[0] === key) }

function search(text, english) {
    const query = text.trim().toLowerCase().replace(/ё/g,"е")
    const explicit = /^(?:настройки|settings|set)(?:\s|$)/.test(query)
    const term = explicit ? query.replace(/^\S+\s*/,"") : query
    if (!explicit && term.length < 2) return []
    const words = term.split(/\s+/)
    const hits = []
    for (const entry of searchIndex) {
        const t = entry.topic, keys = entry.keys
        const name = t[english ? 3 : 2]
        if (!words.every(word => keys.includes(word))) continue
        hits.push({name, actionKey:t[0], icon:"preferences-system",
                   comment:english ? "Settings" : "Настройки",
                   score:!term ? 0 : name.toLowerCase() === term ? 3 :
                        entry.tokens.includes(term) ? 2 : entry.tokens.some(x => x.startsWith(term)) ? 1 : 0})
    }
    return hits.sort((a,b) => b.score-a.score).slice(0,explicit ? topics.length : 4)
}
