// SPDX-License-Identifier: GPL-3.0-or-later

#include "InputWorkspace.h"
#include "InputDeck.h"
#include "CorefloodDeck.h"

#include <QCheckBox>
#include <QComboBox>
#include <QDir>
#include <QFileDialog>
#include <QFileInfo>
#include <QHeaderView>
#include <QHBoxLayout>
#include <QJsonArray>
#include <QJsonDocument>
#include <QFile>
#include <QSaveFile>
#include <QMessageBox>
#include <QLabel>
#include <QLineEdit>
#include <QPlainTextEdit>
#include <QProcess>
#include <QPushButton>
#include <QScrollArea>
#include <QTabWidget>
#include <QTableWidget>
#include <QTemporaryDir>
#include <QUuid>
#include <QVBoxLayout>
#include <QSet>
#include <algorithm>
#include <utility>

namespace Input
{
Workspace::Workspace(DeckValidator validator, JobRunner runner, FlowCommand flowCommand, QWidget* parent, ModelTemplate model)
    : QWidget(parent), m_model(model), m_schema(manifest(model)), m_tabs(new QTabWidget(this)), m_preview(new QPlainTextEdit(this)),
      m_messages(new QPlainTextEdit(this)), m_validate(std::move(validator)), m_run(std::move(runner)), m_flowCommand(std::move(flowCommand))
{
    setAccessibleName(m_model == ModelTemplate::Coreflood ? "Coreflood Input" : "Black Oil Input");
    m_tabs->setObjectName("opmInputTabs");
    m_tabs->setAccessibleName("Input sections");
    m_preview->setAccessibleName("Deck preview");
    m_messages->setAccessibleName("Validation diagnostics");
    auto* layout = new QVBoxLayout(this);
    auto* title = new QLabel(m_model == ModelTemplate::Coreflood ? m_schema["title"].toString() : QString("Black Oil - three phase, METRIC"), this);
    layout->addWidget(title);
    layout->addWidget(m_tabs, 1);

    for (const auto& sectionValue : m_schema["sections"].toArray())
    {
        const auto section = sectionValue.toObject();
        auto* scroll = new QScrollArea(m_tabs);
        auto* page = new QWidget(scroll);
        auto* form = new QVBoxLayout(page);
        for (const auto& fieldValue : m_schema["fields"].toArray())
        {
            const auto field = fieldValue.toObject();
            if (field["section"] == section["key"] && !field["hidden"].toBool()) form->addWidget(createField(field, page));
        }
        form->addStretch();
        scroll->setWidget(page);
        scroll->setWidgetResizable(true);
        m_tabs->addTab(scroll, section["label"].toString());
    }
    m_preview->setReadOnly(true);
    m_tabs->addTab(m_preview, "Deck preview");

    auto* buttons = new QHBoxLayout();
    auto addButton = [this, buttons](const QString& text, auto action)
    {
        auto* button = new QPushButton(text, this);
        buttons->addWidget(button);
        connect(button, &QPushButton::clicked, this, action);
    };
    addButton("Reset defaults", [this] { if (!m_dryProcess) setValues(defaults(m_schema)); });
    if (m_model == ModelTemplate::Coreflood)
    {
        addButton("Load LAB preset", [this] { resetCorefloodLabPreset(); });
        addButton("Save case...", [this] { saveCorefloodForm(); });
        addButton("Load case...", [this] { loadCorefloodForm(); });
    }
    buttons->addStretch();
    addButton("Validate / Preview", [this] { process(Action::Preview); });
    addButton("Flow dry run", [this] { process(Action::DryRun); });
    addButton("Cancel dry run", [this] { if (m_dryProcess) m_dryProcess->kill(); });
    addButton("Export deck...", [this] { process(Action::Export); });
    addButton("Run Flow...", [this] { process(Action::Run); });
    layout->addLayout(buttons);

    m_messages->setReadOnly(true);
    m_messages->setMaximumHeight(135);
    m_messages->setMaximumBlockCount(400);
    m_messages->setPlaceholderText("Validation diagnostics");
    layout->addWidget(m_messages);
    setValues(defaults(m_schema));
}

QWidget* Workspace::createField(const QJsonObject& spec, QWidget* parent)
{
    auto* container = new QWidget(parent);
    auto* layout = new QVBoxLayout(container);
    layout->setContentsMargins(0, 3, 0, 3);
    const QString label = spec["label"].toString();
    const QString help = spec["help"].toString();
    const QString type = spec["type"].toString();
    QLabel* caption = nullptr;
    if (type != "bool")
    {
        caption = new QLabel(label, container);
        caption->setWordWrap(true);
        caption->setToolTip(help);
        layout->addWidget(caption);
    }

    QWidget* editor = nullptr;
    if (type == "table")
    {
        auto* table = new QTableWidget(container);
        const auto columns = spec["columns"].toArray();
        QStringList labels;
        for (const auto& col : columns) labels << col.toObject()["label"].toString();
        table->setColumnCount(labels.size());
        table->setHorizontalHeaderLabels(labels);
        table->horizontalHeader()->setSectionResizeMode(QHeaderView::Interactive);
        table->horizontalHeader()->setDefaultSectionSize(115);
        table->setMinimumHeight(190);
        table->setMaximumHeight(290);
        table->setSelectionBehavior(QAbstractItemView::SelectItems);
        layout->addWidget(table);
        auto* buttons = new QHBoxLayout();
        auto* add = new QPushButton("Add row", container);
        auto* remove = new QPushButton("Remove selected rows", container);
        buttons->addWidget(add);
        buttons->addWidget(remove);
        buttons->addStretch();
        layout->addLayout(buttons);
        connect(add, &QPushButton::clicked, table, [table, columns]
        {
            const int row = table->rowCount();
            table->insertRow(row);
            for (int c = 0; c < table->columnCount(); ++c)
                table->setItem(row, c, new QTableWidgetItem(valueText(columns[c].toObject()["default"])));
        });
        connect(remove, &QPushButton::clicked, table, [table]
        {
            QSet<int> rows;
            for (const auto* item : table->selectedItems()) rows.insert(item->row());
            auto sorted = rows.values();
            std::sort(sorted.begin(), sorted.end(), std::greater<int>());
            for (int row : sorted) table->removeRow(row);
        });
        editor = table;
    }
    else if (type == "bool")
    {
        auto* check = new QCheckBox(label, container);
        layout->addWidget(check);
        editor = check;
    }
    else if (type == "enum")
    {
        auto* combo = new QComboBox(container);
        for (const auto& option : spec["options"].toArray())
        {
            const auto obj = option.toObject();
            combo->addItem(option.isObject() ? obj["label"].toString() : option.toString(),
                           option.isObject() ? obj["value"].toString() : option.toString());
        }
        layout->addWidget(combo);
        connect(combo, &QComboBox::currentIndexChanged, this, [this, spec]
        {
            if (m_model == ModelTemplate::Coreflood && !m_settingValues && spec["key"].toString() == "orientation")
            {
                auto* nx = findChild<QLineEdit*>("opmInputField_nx");
                auto* nz = findChild<QLineEdit*>("opmInputField_nz");
                if (nx && nz)
                {
                    const QString x = nx->text();
                    nx->setText(nz->text());
                    nz->setText(x);
                }
            }
            updateVisibility();
        });
        editor = combo;
    }
    else if (type == "multiline")
    {
        auto* text = new QPlainTextEdit(container);
        text->setMinimumHeight(100);
        text->setMaximumHeight(160);
        layout->addWidget(text);
        editor = text;
    }
    else
    {
        auto* line = new QLineEdit(container);
        if (type == "file")
        {
            auto* row = new QHBoxLayout();
            auto* browse = new QPushButton("Browse...", container);
            row->addWidget(line, 1);
            row->addWidget(browse);
            layout->addLayout(row);
            connect(browse, &QPushButton::clicked, this, [this, line]
            {
                const auto path = QFileDialog::getOpenFileName(this, "Select corner-point geometry", {}, "Grid includes (*.GRDECL *.INC);;All files (*)");
                if (!path.isEmpty()) line->setText(path);
            });
        }
        else layout->addWidget(line);
        editor = line;
    }
    editor->setToolTip(help);
    editor->setObjectName("opmInputField_" + spec["key"].toString());
    editor->setAccessibleName(label);
    editor->setAccessibleDescription(help);
    if (caption) caption->setBuddy(editor);
    m_fields.append({spec, container, editor});
    return container;
}

QJsonObject Workspace::values() const
{
    QJsonObject result = m_formValues;
    for (const auto& field : m_fields)
    {
        const QString key = field.spec["key"].toString();
        if (const auto* table = qobject_cast<QTableWidget*>(field.editor))
        {
            QJsonArray rows;
            for (int r = 0; r < table->rowCount(); ++r)
            {
                QJsonArray row;
                for (int c = 0; c < table->columnCount(); ++c)
                    row.append(table->item(r, c) ? table->item(r, c)->text() : QString());
                rows.append(row);
            }
            result.insert(key, rows);
        }
        else if (const auto* combo = qobject_cast<QComboBox*>(field.editor))
            result.insert(key, combo->currentData().toString());
        else if (const auto* check = qobject_cast<QCheckBox*>(field.editor))
            result.insert(key, check->isChecked());
        else if (const auto* line = qobject_cast<QLineEdit*>(field.editor))
            result.insert(key, line->text());
        else if (const auto* text = qobject_cast<QPlainTextEdit*>(field.editor))
            result.insert(key, text->toPlainText());
    }
    return result;
}

void Workspace::setValues(const QJsonObject& values)
{
    m_settingValues = true;
    m_formValues = values;
    for (const auto& field : m_fields)
    {
        const auto value = values.value(field.spec["key"].toString());
        if (auto* table = qobject_cast<QTableWidget*>(field.editor))
        {
            const auto rows = value.toArray();
            table->setRowCount(rows.size());
            const auto cols = field.spec["columns"].toArray();
            for (qsizetype r = 0; r < rows.size(); ++r)
                for (qsizetype c = 0; c < cols.size(); ++c)
                {
                    const auto cell = rows[r].isObject() ? rows[r].toObject().value(cols[c].toObject()["key"].toString()) : rows[r].toArray().at(c);
                    table->setItem(r, c, new QTableWidgetItem(valueText(cell)));
                }
        }
        else if (auto* combo = qobject_cast<QComboBox*>(field.editor))
            combo->setCurrentIndex(combo->findData(valueText(value)));
        else if (auto* check = qobject_cast<QCheckBox*>(field.editor))
            check->setChecked(value.toBool());
        else if (auto* line = qobject_cast<QLineEdit*>(field.editor))
            line->setText(valueText(value));
        else if (auto* text = qobject_cast<QPlainTextEdit*>(field.editor))
            text->setPlainText(valueText(value));
    }
    m_settingValues = false;
    updateVisibility();
    m_preview->clear();
    m_messages->clear();
}

void Workspace::updateVisibility()
{
    const auto current = values();
    for (const auto& field : m_fields)
        field.container->setVisible(fieldVisible(field.spec, current));
}

void Workspace::showMessages(const QStringList& messages)
{
    m_messages->setPlainText(messages.join('\n'));
}

void Workspace::process(Action action)
{
    if (m_dryProcess) return;
    setFocus();
    auto deck = Input::render(m_schema, values());
    m_preview->setPlainText(deck.text);
    if (!deck.errors.isEmpty())
    {
        showMessages(deck.errors + deck.diagnostics);
        return;
    }
    auto staging = std::make_shared<QTemporaryDir>();
    if (!staging->isValid())
    {
        showMessages({"Could not create a validation directory"});
        return;
    }
    const QString previewFile = staging->filePath("MODEL.DATA");
    QString error = writeDeck(deck, previewFile);
    if (error.isEmpty()) error = m_validate(previewFile);
    if (!error.isEmpty())
    {
        showMessages({error});
        return;
    }
    if (!deck.geometryFile.isEmpty()) deck.geometryFile = staging->filePath("GRID.INC");
    m_tabs->setCurrentWidget(m_preview);
    showMessages(QStringList{"Form and deck parser validation passed."} + deck.diagnostics);
    if (action == Action::DryRun)
    {
        startDryRun(previewFile, staging, deck.diagnostics);
        return;
    }
    if (action == Action::Export)
    {
        QFileDialog dialog(this, "Export ECLIPSE deck", {}, "ECLIPSE decks (*.DATA)");
        dialog.setAcceptMode(QFileDialog::AcceptSave);
        dialog.setDefaultSuffix("DATA");
        dialog.selectFile("MODEL.DATA");
        if (dialog.exec() != QDialog::Accepted) return;
        const QString path = dialog.selectedFiles().first();
        error = writeDeck(deck, path);
        showMessages(QStringList{error.isEmpty() ? "Exported " + path : error} + deck.diagnostics);
    }
    if (action == Action::Run)
    {
        const QString parent = QFileDialog::getExistingDirectory(this, "Select parent directory for simulation");
        if (parent.isEmpty()) return;
        const QString directory = QDir(parent).filePath("INPUT-" + QUuid::createUuid().toString(QUuid::WithoutBraces));
        if (!QDir().mkdir(directory))
        {
            showMessages({"Could not create the simulation directory"});
            return;
        }
        const QString deckPath = QDir(directory).filePath("MODEL.DATA");
        const QString results = QDir(directory).filePath("results");
        error = writeDeck(deck, deckPath);
        if (error.isEmpty()) error = m_validate(deckPath);
        if (error.isEmpty() && !QDir().mkdir(results)) error = "Could not create result directory";
        if (error.isEmpty()) error = m_run(deckPath, results);
        showMessages(QStringList{error.isEmpty() ? "Flow job started. Input: " + deckPath : error} + deck.diagnostics);
    }
}

void Workspace::startDryRun(const QString& path, std::shared_ptr<QTemporaryDir> staging, const QStringList& diagnostics)
{
    const QString program = m_flowCommand ? m_flowCommand() : QString();
    if (program.isEmpty())
    {
        showMessages({"Configure native Windows Flow in ResInsight OPM preferences."});
        return;
    }
    auto* process = new QProcess(this);
    m_dryProcess = process;
    m_tabs->setEnabled(false);
    process->setProcessChannelMode(QProcess::MergedChannels);
    process->setWorkingDirectory(staging->path());
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process]
    {
        m_messages->appendPlainText(QString::fromLocal8Bit(process->readAllStandardOutput()));
    });
    connect(process, &QProcess::finished, this, [this, process, staging](int exitCode, QProcess::ExitStatus exitStatus)
    {
        m_messages->appendPlainText(QString::fromLocal8Bit(process->readAllStandardOutput()));
        m_messages->appendPlainText(exitStatus == QProcess::NormalExit && exitCode == 0
            ? "Flow dry run passed." : "Flow dry run failed or was cancelled.");
        m_tabs->setEnabled(true);
        m_dryProcess = nullptr;
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [this, process, staging](QProcess::ProcessError error)
    {
        if (error == QProcess::FailedToStart)
        {
            m_messages->appendPlainText("Could not start Flow: " + process->errorString());
            m_tabs->setEnabled(true);
            m_dryProcess = nullptr;
            process->deleteLater();
        }
    });
    showMessages(QStringList{"Running native Flow dry run..."} + diagnostics);
    process->start(program, {path, "--enable-dry-run=true", "--output-dir=" + staging->path()});
}

void Workspace::saveCorefloodForm()
{
    if (m_dryProcess) return;
    const QString path = QFileDialog::getSaveFileName(this, "Save Coreflood case", "coreflood_case.json", "Coreflood cases (*.json)");
    if (path.isEmpty()) return;
    const QJsonObject payload{{"schema", "coreflood-studio"}, {"version", 3}, {"state", values()}};
    const auto bytes = QJsonDocument(payload).toJson(QJsonDocument::Indented);
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
        showMessages({"Could not save the Coreflood case: " + file.errorString()});
    else
        showMessages({"Saved " + path});
}

void Workspace::loadCorefloodForm()
{
    if (m_dryProcess) return;
    const QString path = QFileDialog::getOpenFileName(this, "Load Coreflood case", {}, "Coreflood cases (*.json)");
    if (path.isEmpty()) return;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() > 5 * 1024 * 1024)
    {
        showMessages({"Could not read the case or it exceeds 5 MiB."});
        return;
    }
    const auto payload = QJsonDocument::fromJson(file.readAll()).object();
    const int version = payload["version"].toInt();
    if (payload["schema"].toString() != "coreflood-studio" || version < 1 || version > 3 || !payload["state"].isObject())
    {
        showMessages({"Unsupported Coreflood case schema or version."});
        return;
    }
    auto imported = payload["state"].toObject();
    const auto initial = defaults(m_schema);
    for (const auto& key : {"variables", "crossMode", "summaryProfiles", "summaryConnections"})
        if (!imported.contains(key)) imported.insert(key, initial.value(key));
    const auto checked = Input::render(m_schema, imported);
    if (!checked.errors.isEmpty())
    {
        showMessages(checked.errors + checked.diagnostics);
        return;
    }
    setValues(imported);
    showMessages(QStringList{"Loaded " + path} + checked.diagnostics);
}

void Workspace::resetCorefloodLabPreset()
{
    if (m_dryProcess) return;
    if (QMessageBox::question(this, "Load LAB preset", "Replace the current form with the literal LAB source preset?",
                              QMessageBox::Yes | QMessageBox::No) != QMessageBox::Yes) return;
    const auto preset = corefloodPreset(true);
    if (preset.isEmpty()) showMessages({"Could not initialize the LAB preset."});
    else setValues(preset);
}

}
