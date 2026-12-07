# Report Filename Manager discovery

When file name patterns are off, the Role Center notification framework invites
users who can edit report layouts to try them. Eligibility checks the current
company's effective permission to execute **Report Layouts** and modify **Tenant
Report Layout**, including indirect modification through the standard layout
implementation. It does not depend on a permission set name, a Role Center
profile, SUPER, or an Admin Center role.

- Users who can open and edit **Report Filename Setup** get **Open setup**. The
  action only opens the page; the user must explicitly turn patterns on.
- Layout editors without those setup rights are still notified, but are asked
  to contact their administrator instead of receiving an unusable setup action.
- The local notification is sent at most once per user/company session. Closing
  it with **X**, following its setup action, or returning to the Role Center does
  not send it again in that session. A later company session may show it again.
- **Don't show again** disables **Try report file name patterns** in **My
  Notifications** for that user and company. Re-enable that preference to allow
  discovery in a later session.

Persistent opt-out uses the standard My Notifications permissions. Customized
permission sets must allow users to update their notification preferences; this
feature does not grant those permissions or bypass their security filters.

Non-interactive sessions and enabled companies are excluded. This includes new
companies, whose existing initialization enables patterns. Previously disabled
companies, including those explicitly switched off by a user, remain eligible.
Discovery does not enable the feature, change patterns, or reseed defaults.
The existing switched-off warning on the pattern pages is unchanged and is
independent of this discovery preference.
