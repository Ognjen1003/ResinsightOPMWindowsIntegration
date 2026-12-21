// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once
class QMenuBar;
namespace ads { class CDockManager; }

namespace Input
{
void installMenu(QMenuBar* menuBar, ads::CDockManager* dockManager);
}
