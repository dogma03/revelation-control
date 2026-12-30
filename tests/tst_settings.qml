import QtQuick
import QtTest
import "../control/SettingsIndex.js" as Settings

TestCase {
    name: "settings"

    function test_launcher() {
        for (const [q,key] of [["рамки","borders"],["настройки герц","refresh"],["фризы","stalls"],
                ["Settings keyboard","typing"],["износ","energy"],["processes","desktop"],
                ["настройки курсор","interaction"],["микрофон","privacy"],["session","workspace"],
                ["архив","archive"],["настройки прогноз","forecast"],["правила","rules"],
                ["оттенок обоев","openrgb"],["wallpaper hue","openrgb"],
                ["закрытии крышки","lid"],["пробуждения","wakeups"],["system lifetime","lifetime"],
                ["внешний монитор","ddc"],["contrast","ddc"],["длинный снимок","scrollshot"],
                ["субтитры","captions"],["распознавание речи","captions"],["live captions","captions"],
                ["scrolling screenshot","scrollshot"],["удалённые открытые","deleted"],["unlinked","deleted"],
                ["карта диска","disk"],["нагрузка","resources"],["терминал","terminal"],
                ["скриншот","screenshot"],["автозапуск","autostart"],["ssd","temperatures"],["сравнение","compare"],["горячие","shortcuts"],
                ["фоновые","background"],["boot","boot"],["колесо","mouse"],["откат","safety"],["наушники","headphones"]]) {
            const hits = Settings.search(q,false)
            verify(hits.some(row => row.actionKey === key),q)
        }
        compare(Settings.search("рамки",false)[0].actionKey,"borders")
        compare(Settings.search("рамки",true)[0].name,"Window borders")
        compare(Settings.search("settings",true).length,Settings.topics.length)
        compare(Settings.search("ф",false).length,0)
        compare(Settings.find("modules")[1], 10)
        compare(Settings.search("модули",false)[0].actionKey, "modules")
        for (const topic of Settings.topics) {
            compare(Settings.find(topic[0]),topic)
            verify(/^[a-z]+$/.test(topic[0]))
            verify(topic[1]>=0 && topic[1]<=10)
        }
    }
}
