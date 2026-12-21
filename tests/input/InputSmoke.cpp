// SPDX-License-Identifier: GPL-3.0-or-later

#include "InputDeck.h"
#include "InputWorkspace.h"

#include <QApplication>
#include <QFile>
#include <QElapsedTimer>
#include <QProcess>
#include <QThread>
#include <QJsonArray>
#include <QPlainTextEdit>
#include <QPushButton>
#include <QTabWidget>
#include <QTemporaryDir>
#include <iostream>

namespace
{
bool check(bool condition, const char* message)
{
    if (!condition) std::cerr << message << '\n';
    return condition;
}
}

int main(int argc, char** argv)
{
    QApplication app(argc, argv);
    const auto schema = Input::manifest();
    const auto values = Input::defaults(schema);
    const auto base = Input::render(schema, values);
    bool ok = check(base.errors.isEmpty(), "Default Black Oil model rejected");
    if (!base.errors.isEmpty()) std::cerr << base.errors.join('\n').toStdString() << '\n';
    ok &= check(base.text.contains("10 10 3 /") && base.text.contains("PVTO") && base.text.contains("DATES") &&
                !base.text.contains("{{"), "Default deck incomplete");

    auto bad = values;
    bad.insert("NX", 11);
    const auto grid = Input::render(schema, bad);
    ok &= check(!grid.errors.isEmpty() && grid.errors.join(' ').contains("DX"), "Grid count validation missing");
    bad = values;
    bad.insert("PORO", "300*1.1");
    bad.insert("START_DAY", 31);
    bad.insert("START_MONTH", "FEB");
    const auto physical = Input::render(schema, bad);
    ok &= check(physical.errors.join(' ').contains("Porosity") && physical.errors.join(' ').contains("invalid start date"),
                "Physical/date validation missing");
    bad = values;
    auto completions = bad["COMPDAT"].toArray();
    auto row = completions[0].toArray();
    row[0] = "MISSING";
    completions[0] = row;
    bad.insert("COMPDAT", completions);
    ok &= check(Input::render(schema, bad).errors.join(' ').contains("unknown well"), "Well validation missing");

    auto tstep = values;
    tstep.insert("TIME_MODE", "tstep");
    const auto days = Input::render(schema, tstep);
    ok &= check(days.errors.isEmpty() && days.text.contains("\nTSTEP\n") && !days.text.contains("\nDATES\n"), "Schedule switching failed");
    auto corner = values;
    corner.insert("GRID_TYPE", "corner");
    ok &= check(!Input::render(schema, corner).errors.isEmpty(), "Missing INCLUDE accepted");
    QTemporaryDir directory;
    QFile source(directory.filePath("geometry.inc"));
    if (!source.open(QIODevice::WriteOnly)) return 1;
    source.write("SPECGRID\n 10 10 3 1 F /\n");
    source.close();
    corner.insert("GRID_FILE", source.fileName());
    const auto include = Input::render(schema, corner);
    ok &= check(include.errors.isEmpty() && include.text.contains("'GRID.INC'") && !include.text.contains("\nDX\n"), "Geometry switching failed");
    ok &= check(Input::writeDeck(include, directory.filePath("CORNER.DATA")).isEmpty() && QFile::exists(directory.filePath("GRID.INC")),
                "Geometry export failed");

    bool validated = false;
    Input::Workspace widget([&validated](const QString& path)
    {
        validated = QFile::exists(path);
        return QString();
    }, [](const QString&, const QString&) { return QString(); }, [argc, argv]
    {
        return argc > 2 ? QString::fromLocal8Bit(argv[2]) : QString();
    });
    auto* tabs = widget.findChild<QTabWidget*>();
    ok &= check(tabs && tabs->count() == 9, "Input tabs missing");
    for (auto* button : widget.findChildren<QPushButton*>())
        if (button->text() == "Validate / Preview") button->click();
    ok &= check(validated && tabs && tabs->currentIndex() == 8, "UI preview path failed");

    if (argc > 2)
    {
        for (auto* button : widget.findChildren<QPushButton*>())
            if (button->text() == "Flow dry run") button->click();
        QElapsedTimer timer;
        timer.start();
        while (timer.elapsed() < 30000)
        {
            app.processEvents();
            bool finished = false;
            for (const auto* output : widget.findChildren<QPlainTextEdit*>())
                finished |= output->toPlainText().contains("Flow dry run passed.");
            if (finished) break;
            QThread::msleep(20);
        }
        bool passed = false;
        for (const auto* output : widget.findChildren<QPlainTextEdit*>())
            passed |= output->toPlainText().contains("Flow dry run passed.");
        ok &= check(passed, "Native Flow dry run from Input UI failed");
    }

    if (argc > 1 && base.errors.isEmpty())
        ok &= check(Input::writeDeck(base, QString::fromLocal8Bit(argv[1])).isEmpty(), "Could not export SPE1");
    return ok ? 0 : 1;
}
