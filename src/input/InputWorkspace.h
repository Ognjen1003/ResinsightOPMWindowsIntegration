// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include "InputDeck.h"
#include <QList>
#include <QWidget>
#include <functional>
#include <memory>

class QPlainTextEdit;
class QProcess;
class QTemporaryDir;
class QTabWidget;

namespace Input
{
class Workspace : public QWidget
{
public:
    using DeckValidator = std::function<QString(const QString&)>;
    using JobRunner = std::function<QString(const QString&, const QString&)>;
    using FlowCommand = std::function<QString()>;
    Workspace(DeckValidator validator, JobRunner runner, FlowCommand flowCommand = {}, QWidget* parent = nullptr,
              ModelTemplate model = ModelTemplate::BlackOil);

private:
    struct Field
    {
        QJsonObject spec;
        QWidget* container;
        QWidget* editor;
    };

    QWidget* createField(const QJsonObject& spec, QWidget* parent);
    QJsonObject values() const;
    void setValues(const QJsonObject& values);
    void updateVisibility();
    enum class Action { Preview, Export, Run, DryRun };
    void process(Action action);
    void startDryRun(const QString& path, std::shared_ptr<QTemporaryDir> staging, const QStringList& diagnostics);
    void saveCorefloodForm();
    void loadCorefloodForm();
    void resetCorefloodLabPreset();
    void showMessages(const QStringList& messages);

    ModelTemplate m_model;
    QJsonObject m_schema;
    QJsonObject m_formValues;
    bool m_settingValues = false;
    QList<Field> m_fields;
    QTabWidget* m_tabs;
    QPlainTextEdit* m_preview;
    QPlainTextEdit* m_messages;
    DeckValidator m_validate;
    JobRunner m_run;
    FlowCommand m_flowCommand;
    QProcess* m_dryProcess = nullptr;
};
}
