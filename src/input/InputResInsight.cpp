// SPDX-License-Identifier: GPL-3.0-or-later

#include "InputResInsight.h"
#include "InputWorkspace.h"

#include "RiaPreferencesOpm.h"
#include "RifOpmFlowDeckFile.h"
#include "RimTools.h"
#include "RimProject.h"
#include "Riu3DMainWindowTools.h"
#include "RiuDockWidgetTools.h"
#include "Jobs/RimJobCollection.h"
#include "Jobs/RimOpmFlowJob.h"

#include "DockManager.h"
#include "DockAreaWidget.h"
#include "DockWidget.h"
#include <QAction>
#include <QFileInfo>
#include <QMenu>
#include <QMenuBar>
#include <QPointer>

namespace
{
QString validateDeck(const QString& path)
{
    RifOpmFlowDeckFile deck;
    const auto result = deck.loadDeck(path.toStdString());
    return result ? QString() : QString::fromStdString(result.error());
}

QString runJob(const QString& data, const QString& workingDirectory)
{
    if (!RiaPreferencesOpm::current()->validateFlowSettings() || RiaPreferencesOpm::current()->useWsl())
        return "Configure native Windows Flow in ResInsight OPM preferences.";
    if (!RimProject::current()) return "Open or create a ResInsight project first.";
    auto* collection = RimTools::jobCollection();
    if (!collection) return "Open or create a ResInsight project first.";
    auto* job = new RimOpmFlowJob;
    job->setName(QFileInfo(data).baseName().toUpper());
    job->setInputDataFile(data);
    job->setWorkingDirectory(workingDirectory);
    job->setAutoLoadResults(true);
    collection->addNewJob(job);
    Riu3DMainWindowTools::selectAsCurrentItem(job);
    return job->execute() ? QString() : QString("Flow job could not start. See the ResInsight Messages panel.");
}
}

void Input::installMenu(QMenuBar* menuBar, ads::CDockManager* dockManager)
{
    auto* menu = menuBar->addMenu("&Input");
    auto addModel = [menu, dockManager](const QString& name, const QString& title, const QString& id, ModelTemplate model)
    {
        auto* action = menu->addAction(name);
        QObject::connect(action, &QAction::triggered, menu, [dockManager, title, id, model, dock = QPointer<ads::CDockWidget>()]() mutable
        {
            if (!dock)
            {
                dock = RiuDockWidgetTools::createDockWidget(title, id, dockManager);
                dock->setWidget(new Workspace(validateDeck, runJob, []
                {
                    auto* preferences = RiaPreferencesOpm::current();
                    return preferences->useWsl() ? QString() : preferences->opmFlowCommand();
                }, dock, model));
                dockManager->addDockWidget(ads::DockWidgetArea::CenterDockWidgetArea, dock, dockManager->centralWidget()->dockAreaWidget());
            }
            dock->toggleView(true);
            dock->setAsCurrentTab();
        });
    };
    addModel("Black Oil model", "Input", "OpmInputWorkspace", ModelTemplate::BlackOil);
    addModel("Coreflood model", "Coreflood Input", "OpmCorefloodWorkspace", ModelTemplate::Coreflood);
}
