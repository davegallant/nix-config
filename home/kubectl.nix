{
  # User preferences for every kubectl call, including through kubecolor.
  # Scripts that delete unattended need --interactive=false.
  home.file.".kube/kuberc".text = ''
    apiVersion: kubectl.config.k8s.io/v1beta1
    kind: Preference
    defaults:
    - command: delete
      options:
      - name: interactive
        default: "true"
  '';
}
