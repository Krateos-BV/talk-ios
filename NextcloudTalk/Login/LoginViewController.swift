//
// SPDX-FileCopyrightText: 2025 Nextcloud GmbH and Nextcloud contributors
// SPDX-License-Identifier: GPL-3.0-or-later
//

import Foundation
import NextcloudKit

@objc protocol LoginViewControllerDelegate: AnyObject {
    func loginViewControllerDidFinish()
}

@objcMembers
class LoginViewController: UIViewController, UITextFieldDelegate, NCCertificateDelegate, DetailedOptionsSelectorTableViewControllerDelegate, AuthenticationViewControllerDelegate, QRScannerViewControllerDelegate {

    weak var delegate: LoginViewControllerDelegate?

    var authenticationViewController: AuthenticationViewController?
    var importedNextcloudFilesAccounts: [NKShareAccounts.DataAccounts] = []

    @IBOutlet weak var appLogoImageView: UIImageView!
    @IBOutlet weak var serverTextField: UITextField!
    @IBOutlet weak var activityIndicatorView: UIActivityIndicatorView!
    @IBOutlet weak var serverLabel: UILabel!
    @IBOutlet weak var loginButton: UIButton!
    @IBOutlet weak var importAccountButton: UIButton!
    @IBOutlet weak var qrCodeButton: UIButton!
    @IBOutlet weak var cancelButton: UIButton!

    // XeniaCloud is a single-tenant white-label client — there is only ever one valid server.
    static let xeniaCloudServerURL = "https://portal.xeniacloud.eu"

    /// Whether another server may be used, which only the UI tests of a Debug build do (XNT-191).
    static var isServerUnlocked: Bool {
        #if XENIA_TEST_SERVER_UNLOCK
        return ProcessInfo.processInfo.arguments.contains("-TestEnvironment")
        #else
        return false
        #endif
    }

    /// The server to sign in to for a requested address, or `nil` if the address is refused.
    ///
    /// A QR code, a `nextcloudtalk://login` link and a Files app account all bring their own server
    /// address, so every one of them has to pass here before anything is sent to it (XEN-563).
    /// An accepted address is replaced by ``xeniaCloudServerURL``.
    nonisolated static func loginServer(for address: String, unlocked: Bool) -> String? {
        if unlocked {
            return address
        }

        guard let components = URLComponents(string: address),
              let allowed = URLComponents(string: xeniaCloudServerURL),
              components.scheme?.lowercased() == allowed.scheme,
              components.host?.lowercased() == allowed.host,
              components.port == nil || components.port == 443,
              components.user == nil, components.password == nil,
              components.path.isEmpty || components.path == "/",
              components.query == nil, components.fragment == nil
        else { return nil }

        return xeniaCloudServerURL
    }

    var backgroundGradientLayer: CAGradientLayer?

    @IBAction func loginButtonPressed(_ sender: Any) {
        startLoginProcess()
    }
    @IBAction func importAccountButtonPressed(_ sender: Any) {
        presentImportedAccountsSelector()
    }
    @IBAction func qrCodeButtonPressed(_ sender: Any) {
        let qrScannerViewController = QRScannerViewController()
        qrScannerViewController.delegate = self
        present(qrScannerViewController, animated: true)
    }
    @IBAction func cancelButtonPressed(_ sender: Any) {
        dismiss(animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Login view background gradient (fallback flat color underneath, in case the layer fails to draw)
        view.backgroundColor = NCAppBranding.brandColor()
        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = [
            UIColor(red: 0x00 / 255.0, green: 0x12 / 255.0, blue: 0x33 / 255.0, alpha: 1).cgColor,
            UIColor(red: 0x00 / 255.0, green: 0x22 / 255.0, blue: 0x66 / 255.0, alpha: 1).cgColor,
            UIColor(red: 0x00 / 255.0, green: 0x33 / 255.0, blue: 0x99 / 255.0, alpha: 1).cgColor
        ]
        gradientLayer.locations = [0.0, 0.55, 1.0]
        gradientLayer.startPoint = CGPoint(x: 0.33, y: 0.0)
        gradientLayer.endPoint = CGPoint(x: 0.67, y: 1.0)
        gradientLayer.frame = view.bounds
        view.layer.insertSublayer(gradientLayer, at: 0)
        backgroundGradientLayer = gradientLayer

        // App logo
        self.appLogoImageView.image = UIImage(named: "loginLogo")

        // Server TextField — XeniaCloud is single-tenant, so the server is fixed and not user-editable.
        //
        // The one exception is the UI test suite. Its shared launchAndLogin() helper taps this
        // field and types TestConstants.server to reach the per-version Nextcloud container CI
        // starts, and a disabled UITextField cannot take keyboard focus, so locking it
        // unconditionally made every UI test fail at login (XNT-191).
        //
        // Honour the -TestEnvironment launch argument the helper already sets — but only behind
        // a compile-time flag, so the escape hatch cannot exist in a shipped binary and the
        // single-tenant guarantee holds for every real user.
        //
        // XENIA_TEST_SERVER_UNLOCK is set in SWIFT_ACTIVE_COMPILATION_CONDITIONS on this
        // target's Debug configuration only. Note it is deliberately NOT `#if DEBUG`: this
        // project never defines DEBUG for the app target in any configuration (upstream does
        // not either — com.nextcloud.Talk has SWIFT_ACTIVE_COMPILATION_CONDITIONS unset in
        // both Debug and Release), so a `#if DEBUG` guard here compiles to false even in a
        // debug build and silently does nothing. Our own flag is the only reliable signal.
        //
        // Leaving the field empty and enabled in that case is exactly upstream's behaviour:
        // upstream never pre-fills it, it just shows the placeholder and waits for input.
        serverTextField.delegate = self
        let isUITestEnvironment = LoginViewController.isServerUnlocked
        serverTextField.isEnabled = isUITestEnvironment
        if !isUITestEnvironment {
            serverTextField.text = LoginViewController.xeniaCloudServerURL
        }
        serverTextField.textColor = NCAppBranding.brandTextColor()
        serverTextField.tintColor = NCAppBranding.brandTextColor()
        serverTextField.layer.borderColor = NCAppBranding.brandTextColor().cgColor
        serverTextField.layer.borderWidth = 1
        serverTextField.layer.cornerRadius = 8
        serverTextField.layer.masksToBounds = true
        let paddingView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 40))
        serverTextField.leftView = paddingView
        serverTextField.leftViewMode = .always
        serverTextField.rightView = paddingView
        serverTextField.rightViewMode = .always
        serverLabel.textColor = NCAppBranding.brandTextColor()
        serverLabel.text = NSLocalizedString("Signing in to your XeniaCloud account.", comment: "")

        // Login button
        loginButton.setTitle(NSLocalizedString("Log in", comment: ""), for: .normal)

        // QR code button
        qrCodeButton.setTitle(NSLocalizedString("Scan QR code", comment: ""), for: .normal)
        qrCodeButton.isHidden = !QRScannerViewController.isDataScannerSupported()

        // Import account button
        importAccountButton.setTitle(NSLocalizedString("Import account", comment: ""), for: .normal)

        // Buttons style
        [loginButton, qrCodeButton, importAccountButton].forEach { button in
            button.backgroundColor = NCAppBranding.brandColor()
            button.layer.borderColor = NCAppBranding.brandTextColor().cgColor
            button.layer.cornerRadius = 12
            button.layer.borderWidth = 1
            button.clipsToBounds = true

            // Highlighted style
            button.setTitleColor(NCAppBranding.brandTextColor().withAlphaComponent(0.5), for: .highlighted)
            if let buttonImage = button.image(for: .normal) {
                button.setImage(buttonImage.withTintColor(NCAppBranding.brandTextColor().withAlphaComponent(0.5), renderingMode: .alwaysOriginal), for: .highlighted)
            }
        }

        // Activity indicator
        activityIndicatorView.color = NCAppBranding.brandTextColor()
        activityIndicatorView.isHidden = true

        // Cancel button
        cancelButton.setTitle(NSLocalizedString("Cancel", comment: ""), for: .normal)
        cancelButton.setTitleColor(NCAppBranding.brandTextColor(), for: .normal)
        cancelButton.isHidden = !(multiAccountEnabled.boolValue && NCDatabaseManager.sharedInstance().numberOfAccounts() > 0)

        // Check for Nextcloud Files app accounts
        checkFilesAppAccounts()

        // Add tap gesture recognizer to dismiss keyboard
        view.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        backgroundGradientLayer?.frame = view.bounds
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return NCAppBranding.statusBarStyleForBrandColor()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    // MARK: - Certificate delegate

    func trustedCertificateAccepted() {
        loginButtonPressed(self)
    }

    // MARK: - UITextField delegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        startLoginProcess()
        return true
    }

    func dismissKeyboard() {
        view.endEditing(true)
    }

    // MARK: - Login

    func startLoginProcess() {
        guard let serverTextFieldText = serverTextField.text?.trimmingCharacters(in: .whitespaces),
              !serverTextFieldText.isEmpty else {
            serverTextField.becomeFirstResponder()
            return
        }

        startLoginProcess(serverURL: serverTextFieldText, user: nil)
    }

    func startLoginProcess(serverURL: String, user: String?) {
        var normalizedServerURL = serverURL.lowercased()

        // Check whether baseUrl contain protocol. If not add https:// by default.
        if !normalizedServerURL.hasPrefix("https://"), !normalizedServerURL.hasPrefix("http://") {
            normalizedServerURL = "https://" + serverURL
        }

        // Remove trailing slash
        if normalizedServerURL.hasSuffix("/") {
            normalizedServerURL.removeLast()
        }

        // Check if valid URL
        if URL(string: normalizedServerURL) == nil {
            showAlert(
                title: NSLocalizedString("Invalid server address", comment: ""),
                message: NSLocalizedString("Please check that you entered a valid server address.", comment: ""))
            return
        }

        guard let allowedServerURL = LoginViewController.loginServer(for: normalizedServerURL, unlocked: LoginViewController.isServerUnlocked) else {
            showUnsupportedServerAlert()
            return
        }

        normalizedServerURL = allowedServerURL

        // Set normalized server URL string in text field
        serverTextField.text = normalizedServerURL

        // Remove stored cookies
        HTTPCookieStorage.shared.cookies?.forEach { cookie in
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }

        // Start animating activity indicator
        activityIndicatorView.startAnimating()
        activityIndicatorView.isHidden = false

        // Check if valid Nextcloud server
        NCAPIController.sharedInstance().getServerCapabilities(forServer: normalizedServerURL) { serverCapabilities, error in
            self.activityIndicatorView.stopAnimating()
            self.activityIndicatorView.isHidden = true

            if let error {
                if error.underlyingError.code == NSURLErrorServerCertificateUntrusted {
                    DispatchQueue.main.async {
                        NCCertificate.shared
                            .presentViewControllerCertificate(
                                withError: error.underlyingError,
                                viewController: self,
                                delegate: self)
                    }
                } else {
                    self.showServerNotFoundAlert(withError: error.underlyingError.localizedDescription)
                }
            } else {
                if let serverCapabilities = serverCapabilities as? [String: Any], let capabilities = serverCapabilities["capabilities"] as? [String: Any] {
                    if let talk = capabilities["spreed"] as? [String: Any], let features = talk["features"] as? [String], !features.isEmpty {
                        if features.contains(TalkCapability.minimumRequired.rawValue) {
                            self.presentAuthenticationViewController(serverURL: normalizedServerURL, user: nil)
                        } else {
                            self.showAlert(
                                title: String(format: NSLocalizedString("%@ version not supported", comment: "{app name} version not supported"), talkAppName),
                                message: String(format: NSLocalizedString("Please update your server with the latest %@ version available.", comment: "Please update your server with the latest {app name} version available."), talkAppName))
                        }
                    } else {
                        self.showAlert(
                            title: String(format: NSLocalizedString("%@ not installed", comment: "{app name} is not installed"), talkAppName),
                            message: String(format: NSLocalizedString("It seems that %@ is not installed in your server.", comment: "It seems that {app name} is not installed in your server."), talkAppName))
                    }
                } else {
                    self.showServerNotFoundAlert(withError: nil)
                }
            }
        }
    }

    func presentAuthenticationViewController(serverURL: String, user: String?) {
        guard let serverURL = LoginViewController.loginServer(for: serverURL, unlocked: LoginViewController.isServerUnlocked) else {
            showUnsupportedServerAlert()
            return
        }

        let authenticationVC = AuthenticationViewController(serverUrl: serverURL)
        authenticationVC.delegate = self
        authenticationVC.user = user
        authenticationViewController = authenticationVC

        let authenticationNC = UINavigationController(rootViewController: authenticationVC)
        present(authenticationNC, animated: true)
    }

    // MARK: - Files app accounts

    func checkFilesAppAccounts() {
        guard useAppsGroup.boolValue, NCUtils.isNextcloudAppInstalled(),
              let appsGroupFolderURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appsGroupIdentifier),
              let filesAccounts = NKShareAccounts().getShareAccount(at: appsGroupFolderURL, application: UIApplication.shared)
        else {
            importAccountButton.isHidden = true
            return
        }

        let talkAccounts = NCDatabaseManager.sharedInstance().allAccounts()
        for fileAccount in filesAccounts {
            var accountAlreadyIncluded = false
            for talkAccount in talkAccounts {
                if talkAccount.server.caseInsensitiveCompare(fileAccount.url) == .orderedSame,
                   talkAccount.user.caseInsensitiveCompare(fileAccount.user) == .orderedSame {
                    accountAlreadyIncluded = true
                }
            }
            // Only offer accounts which are allowed to sign in (XEN-563)
            let isAllowed = LoginViewController.loginServer(for: fileAccount.url, unlocked: LoginViewController.isServerUnlocked) != nil

            if !accountAlreadyIncluded, isAllowed {
                importedNextcloudFilesAccounts.append(fileAccount)
            }
        }

        importAccountButton.isHidden = importedNextcloudFilesAccounts.isEmpty
    }

    func presentImportedAccountsSelector() {
        var importedAccounts = [DetailedOption]()
        for filesAccount in importedNextcloudFilesAccounts {
            let option = DetailedOption()
            option.identifier = filesAccount.user
            if let name = filesAccount.name, !name.isEmpty {
                option.title = name
            } else {
                option.title = filesAccount.user
            }
            option.subtitle = filesAccount.url
            option.image = filesAccount.image

            importedAccounts.append(option)
        }

        let accountSelectorVC = DetailedOptionsSelectorTableViewController(accounts: importedAccounts, andStyle: .insetGrouped)
        accountSelectorVC.title = NSLocalizedString("Import account", comment: "")
        accountSelectorVC.delegate = self
        let accountSelectorNC = NCNavigationController(rootViewController: accountSelectorVC)
        self.present(accountSelectorNC, animated: true)
    }

    // MARK: - DetailedOptionSelector delegate

    func detailedOptionsSelector(_ viewController: DetailedOptionsSelectorTableViewController, didSelectOptionWithIdentifier option: DetailedOption) {
        dismiss(animated: true) {
            self.presentAuthenticationViewController(serverURL: option.subtitle, user: option.identifier)
        }
    }

    func detailedOptionsSelectorWasCancelled(_ viewController: DetailedOptionsSelectorTableViewController) {
        dismiss(animated: true)
    }

    // MARK: - Alerts

    func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: {[weak self] _ in
            self?.serverTextField.becomeFirstResponder()
        }))
        self.present(alert, animated: true)
    }

    func showUnsupportedServerAlert() {
        showAlert(
            title: NSLocalizedString("Server not supported", comment: ""),
            message: String(format: NSLocalizedString("You can only sign in to %@.", comment: "You can only sign in to {server address}."), LoginViewController.xeniaCloudServerURL))
    }

    func showServerNotFoundAlert(withError error: String?) {
        if isBrandedApp.boolValue {
            if let error {
                self.showAlert(
                    title: NSLocalizedString("Server not found", comment: ""),
                    message: String(format: "%@\n%@", error, NSLocalizedString("Please check that you entered the correct server address.", comment: "")))

            } else {
                self.showAlert(
                    title: NSLocalizedString("Server not found", comment: ""),
                    message: NSLocalizedString("Please check that you entered the correct server address.", comment: ""))
            }
        } else {
            if let error {
                self.showAlert(
                    title: NSLocalizedString("Nextcloud server not found", comment: ""),
                    message: String(format: "%@\n%@", error, NSLocalizedString("Please check that you entered the correct Nextcloud server address.", comment: "")))

            } else {
                self.showAlert(
                    title: NSLocalizedString("Nextcloud server not found", comment: ""),
                    message: NSLocalizedString("Please check that you entered the correct Nextcloud server address.", comment: ""))
            }
        }
    }

    // MARK: - AuthenticationViewController delegate

    func authenticationViewControllerDidFinish(_ viewController: AuthenticationViewController) {
        if viewController == authenticationViewController {
            delegate?.loginViewControllerDidFinish()
        }
    }

    // MARK: - QRScannerViewControllerDelegate

    func qrScanner(_ scanner: QRScannerViewController, didScanNextcloudLogin serverURL: String, user: String, password: String) {
        guard let serverURL = LoginViewController.loginServer(for: serverURL, unlocked: LoginViewController.isServerUnlocked) else {
            showUnsupportedServerAlert()
            return
        }

        NCSettingsController.sharedInstance().addNewAccount(forUser: user, withToken: password, inServer: serverURL)
        delegate?.loginViewControllerDidFinish()
    }

    func qrScanner(_ scanner: QRScannerViewController, didScanNextcloudOnetimeLogin serverURL: String, user: String, onetimeToken: String) {
        // Check before the token exchange, so the one-time token is never sent to another server
        guard let serverURL = LoginViewController.loginServer(for: serverURL, unlocked: LoginViewController.isServerUnlocked) else {
            showUnsupportedServerAlert()
            return
        }

        NotificationPresenter.shared().present(text: NSLocalizedString("Trying to login…", comment: "Waiting message when trying to login with QR code"))
        NotificationPresenter.shared().displayActivityIndicator(true)

        // We received a onetime login token and need to convert it to a permanent one. The token only allows to retrieve a permanent one, no other routes allowed
        NCAPIController.sharedInstance().getAppPassword(forServer: serverURL, withUsername: user, andPassword: onetimeToken, isOnetimeToken: true) { [weak self] permanentAppToken in
            NotificationPresenter.shared().dismiss()

            guard let permanentAppToken else {
                self?.showAlert(
                    title: NSLocalizedString("Could not login with QR code", comment: ""),
                    message: NSLocalizedString("The token might be used already or is expired. Please generate a new QR code and retry.", comment: ""))

                return
            }

            NCSettingsController.sharedInstance().addNewAccount(forUser: user, withToken: permanentAppToken, inServer: serverURL)
            self?.delegate?.loginViewControllerDidFinish()
        }
    }
}
