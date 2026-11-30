# Prints the tab titles of the Windows Terminal window holding team tabs ("T<n> <role>"), one per line in tab order.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$A = [System.Windows.Automation.AutomationElement]; $S = [System.Windows.Automation.TreeScope]
$win = New-Object System.Windows.Automation.PropertyCondition($A::ClassNameProperty, 'CASCADIA_HOSTING_WINDOW_CLASS')
$tab = New-Object System.Windows.Automation.PropertyCondition($A::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
foreach ($w in $A::RootElement.FindAll($S::Children, $win)) {
  $names = @($w.FindAll($S::Descendants, $tab) | % { $_.Current.Name })
  if ($names | ? { $_ -match '^T\d+ ' }) { $names; exit 0 }
}
