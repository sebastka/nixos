{ config, lib, ... }:

let
  # Every host's host keys, trusted on every host (programs.ssh.knownHosts, below), for its short name and its FQDN:
  # - Ed25519: pre-generated, installed by hand or bin/install-host (backed up in secrets/<host>-ssh-host-key.sops.yaml,
  #   PGP only): the host's sops key derives from it (sops.age.sshKeyPaths, ./default.nix), so sops can't install it;
  # - ML-DSA-44/Ed25519 (hybrid post-quantum, NixOS 26.11's new default): installed by sops-nix from the host's own
  #   secrets (secrets/<host>.sops.yaml, ssh_host_mldsa44_ed25519_key). Clients pick the best one they support:
  #   OpenSSH with ML-DSA (10.6 here) the hybrid one, older ones (and Paramiko) Ed25519.
  publicHostKeys = {
    geras = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN5F4tGsBn04q+EMOlVyawiG+bn5+hL83bv6aOXfdsxf"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAkvS5iEywTmUItpW8DT9azW3YJE/8veMfjgtpTXXoHzMbWrkEyyTQuNO0YJRptGX0HOAtwk27LDJQvZM2fBJv0J41qhlppzkZOxPp9Kjtm6EzWch5DGeCmU9vyFI4uZ6fCM8+fMcQRlXDb3wLyOMqI8GBPuLI4fXEYQo6Ew82y+FkInh82MFGJ7UOpTZ3zZkT1G/mancYAkIge0nxm0OpHmkuG/u628YzzkM592WZ8ROAeZ7L/3zWn1TSy8MiMpppBGH+4ivtBue2TTDRa/8i5vybatRWNt7owispAL7SC1LLmqUCcG1bOhucOQOlO+E7USye1QzR9GwoWORrIBvvDHwyNMEHG9DlYNY0Mo9zQIYzvjnSU320BSSTtr+6lqFID3rcpXV6/0Ooox1gRQAA6vJIfEBG1Il3IVW8y/Za5vbm192tLLu1QvUkiap4dzWUjGq/251tDXGGpPPbNggsoHwp/M5wb2vAZMNuk8CB687nwrmzqJp9RgIyMXuKihm8B6DvnB3nqWtgu/plhIxi63J0/JB0DqL4RgY3r4WdwbnZoFqeUL4UUeExNZh0sSaJh+SSdvyI2CZrwekYN0togSHdMsNP21y6Bc8PSEPPr8A7VUHaMIAHn1SDlJscRjUV1q2a6JsOG76x1SIWH9HR0MuYvm7sRUbgrSb4s6ALKQ0FCtV+Bc8+e8zkPX5z8rEMH4WmxthcdHyla/SXc8QJknTuAPY1q6JSsXUKJ91rPi04i3uFjbne4GVvCQhwAX7ivWUPZQDxpB6kYqj+3mafhj77SQGIJdnL7bQxcLoqyK2T0lpWtrzMGx7uPqtm6fiKsG1pwv/2MBvwsR5bCsv9KmZ9Kp41+q5ihqMH6pD0VYXr0t31OCLEQYeTV282fxsMiEOYdBvSAr3RXpyfUJ6wfFIdZS+hukxS9sKt5uAkvF8ZYPjjW6fLgEi9NBb4h98K25WwzbUc4aTMAshf8BkKpXjkFGhTb2o1QRmH3RHF2Vau8b5hPDJjZlUp6WvUEpWy57WHr+/rJSp3ZfJagf0lT3OyO/aiY+uoiHJf9NYhnytyJdAkZFLrA+KaPncwcomLPBPtXImuPZGrVii9RpACNv49Qja73yUFfYeDjbpcYL6cjsoFn8Efp5TrIL10gS2ZIyDard51FysLq2EGDckRhnOLTVNdJ//raS+A+9UxAZIarxs0Z293Nnn/p8kuTNGQRlDVYhCz904ZG7C1s7yHBj49itxKliYlQeE2MDRIo46TKz8Re8BiCCnME75ba8agipofn2SqhG/TsWip93tBP7/4lssrTA6WzXtIMr5cHM35FnYiFUQ9rL+YLdzKYxFYMgkfMDhNJ7txJzTvMLM4kf6B7SXdWAS9N8blKVzyNvk2eYLuqJWNuQgfPxsVhO5DQGfUpQq61DF6vgsuJ1zh7i//wR/JEde7+fDACUxyh3qHaScnD/Dz06EBKW8OiLAGZwfeGiXbSP/q2YkZUwuwIddW/HV7uaS4rbGY0x6dzOK4TmMM1Iyz9vABdKeAAYZ08MYBxRiEPZPnKoH/eCm0dmKGtNraKtmaMGWSjETFhqqNnGgx34NNS9lqolzcNIADf/wAVlXbPdZLK3ueu5LXXkSopbe3AFeoWKGJbtb9B7QwklYtVJMkY+Pe5svL8VKUNLh27HzqhuHuxRozPGNOLVcdGko17rTt7+KWrtcL6/hIwrY7q5AdRIgiAEIDK7DDKQt1Ga29+Jhol/Gpovf9q3CnregJyX2gh60KwqZGEC7P1nPjIhqfpodmgcLSVabq"
    ];
    zeus = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG9psu/NezOCO5wKx9C/BFkedhU0NC0u2NvguQPMc1ot"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAWqXTnvFwL72eeXmTTyRV/3kaNRD3IQH1wzfYL4saGgkVK2sD8IizpbFWwcmSzd4lUigxgxr/AxsjLTC2s4FKBwx/rTAiyQnMt8IGROfIEX7+uqej1AaelR3vsZpmEjdXXZpWtqlBjjP8AwLvaeUPKJ3cJn7i/875AoZDP1fRhX7LBZtpKxP3jctzMpNlW+1HSjGFY7r3ZVfnP3AkbvPYMUgF29KsXBIEXKTn/DnM5yOerDkrasDPcIegORueUkLxTyTmGo4vxGBl4SXdLkoJwjyFPFDucS4xtW5smKPmj3bp9oPZjKeVO5AI1DMnOB9Et+r2PhYs5hGo4bUXezfKRBlVjFTjpMPBaU6NB277tNNVnLmK2MEkvx83fn+RCMcjyJvrOK9IWfxlmwEijGlGRNso3H7J3f+G2JaDm5gyngqikjlTKE+otvA8GsMPOx1nJrPC60eE9kKMmTFApXhxUlZApSWAEN79mfHb2tK2iucWDQ9ywJ42rEgvhsm+kDfUvNQUwSdA/rM2sm1gdo2WLOA6clq992cnhAUwQVs4TzcTFP/iZtK/5uDEnTCOala9lkVPJAZPb4J67ZFhOvIF7QI3jNIGgO7Mp0I8RS9F7m5a0/bmS14mxshe1uePYR3UcMNPc8kjx9xljgnLyP0uYee7nwKEwPxxFMi1e3S1KR/Unemh3T7DQuZ3lh6v7IS8kU4zzDhNwyRiVLC5dDRxmMZeeqWYHEBtwMnmI2/dDpp1NQSR0sy/2m22FnH3DsuKeW+0CCHjmlom15cbmEdd8sU5tSNFkVE11WO62lCZOicNGDhYBM7Y6wD0WWu5zsX/8lKgk/kC1sOB2UszIqjZUBLpTSPdreBs0xkIUTOZpIbHD0kYPNMON6UFEdvNjOFEDMcTyJ8p5PtdogxHuoTosYxQjt16JCrGi+V/+kHODc0n7aqnDRr5IpxR42NFsEl0yd504sg/MZSwt6nSBbmouHFj84VJfOCaaXLWj0ePpfwqzSZjPrFRcJiJERhcQT6DwSa8OsSAu5sbjZuOSgG0UvMfBXmFNUdtClDNJqNWEhOF6C8id3vu1lMKX9w/XZNe7tKinOsiKGgs5+3ssiHEKeIfnheCYnNedQZPV4z0P9C7Lq9wd/aYSeA6Q5wwU3VAWJt4kymm21gkOs2ksdQdhWtQi/fIQy2bJ+Ts7GJ/Lbc1tKeB+4MVQNqV99H2DJoyZCzGLeh9ONUWm3ItgDAPw0ukF/x6s5Askzszwdv3ykwsryNecA7VY/i4sIMdzGE4nyveZYWoISYyAHMowSUzy+c+BTX974EMrwQDJ4ZZwpWQJ+c1boElOBJOWC2oURL6fvSnxBn29IiJm8YFn71QRKinzZqgaPg5JKvBmlgkXYJIv5UVOoSoNoqEVdKVIekMXJvR2mxlrRa5LKwUhZYyHE5kaQCZAe6uc1puIxsQHICmff9TloC+A5AZfLMLskzQIa+KRUviXIexGRsCqk0ZhplSPAEZaB9Tb8QU7KsgNJ9dqfsqGkV/TTACwnuq+O7buVfaNF2Q0pKCKJlZLeITqlJDv9wnISahFr1jBVdZixE8HWf8JkYb15pxD751xc6xh9Msv0+8XNTJUooKvh0CdBjSzrsvSVsS1lVOwrNuMpMvBz9wSPqhVSIfsIKycvz3YQZXx5uu875BKM91YvQoOuq4HIX44R3sUWWxfdE69rQ79KPpJ9cKPododh7gUjszh0o7cWHZ3gIzYBUAFO7jTySX1cbvjI6SYYu4yYAJIHyfNgEblkikhqlsdKpfiCqf"
    ];
    hermes = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOC9u+1htkH9v4sUdAddhzGj/b8GtQSiht+cLnAW8+mP"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAsVKj52WpRd9wlL16/LobVdjiFToICpy7q19iik6TRugxUt7Rm5aag6pS6t6uZJ12g4aYnECynDzNzziGj4A9qMO1QpJvE2LfVO9joZjUMdabelPufc0MHhgV0i7RJkc1JkROBtYExpHIWitJcir8tj3NvtMxY7zDZAkBX0imusVbcD4iB5dxNhojLrK5KpYrMFyKk15AYF9EHfxRHO4Ajc9r9shh10H90EZtNXES6wSl88gVJFPGFPN6jwvVPQ1u/Cu8Eq/rzX36nEqMZxWZ01HnJ5zZa0ByG59P0ngPk33y7ws7CD9oDWOhOs8DktTlI+QbtAtk9xzRtzBKJ0XghJL7ry8aQeIv6tx9abkqT9A6fko1H/zgS/Ctp6bSMvVrNLetxZ8vdCsOq+jdvTnC1M4oi+GphJfzd2peMttEzeoHRBHeI86dvTc+Wa55HQiTWyjlW+jKtqTb6HH8v+0cA3yU2RTZAdVUwz/Ws4JE31P2l5ZYhTqYw72nibCkN+xDsLWaAHHQhEgIFAcluVyMsXoTgUy/uMSmAsUG59nx4w+COhvUesvqB06KCFyABsLwJvhunXRaDM0Kzb5c3gElUQln65QaLziiWV6z5n9sFdLwezHONZar2ZHa/JQQPB+S+g4G4nM1TsWw4gFaperSboTC0bqwQDLvVLGhH071O5wiPksyrhnt8o6dSwEKpsZXlGSoHYHG/KDW6AhyTBZaxi1Be5UcIWlfua/waXL++LoGKA0NoAi0j/TSQpn9FqDwd2SPIM8VMFzng0piuUuao2WOK7Yd4Uh9egamgClJKJ5dDOQZ5+u0yXDxj0eY5vBiY0BO4zeT6KkOS58EMdxfsAlEk/rWUaOcioNJQ2RCOjnPq0LHDFv9nEvv6K4ceUDwhB+TA1eyibfHmIfNWEQHCL0ctXYWxooiQ0TuJ52F0D3GTGAEHXdItU0QvNdce1QCEtt4W8eDfCQyPhaxE4Hhoph/ww6a7O6oSPCJ44qTf4hpkfFP3BC1XDUO2NjVAoQLaHN0QLnZgcJ4rLvPXYmFsfE9IJ8NY9n0ccam2RVL0O6W9VJDXKWZaECltd8/eCViMNx8Pwv7XuzW5WfIN/2fDGU6JW7D/IqOQE45pvC0W8L0o5dbzs1t86dxGzV7YmbsOAMw0Hoy0+uFel4ATg1MKRcrjh1XtEmxzwdpkkEanZe1W8D1+daduS1IPruuk81wiWS5/vqEf9mXa78Ub6U5wHBnFW+etq6AB7dka/blRzKR7cIZnpMTL69FKhke9W1cxovpmHvPut7YvxfYlhdudNsxhXjb3HAbrQO8aooH+kmmIlDs2scg0woQHrypqxOhIPCDMYTqew4FngwjE9xIyGSoEsGao8lJv08ORczzhv46oINTOE6cKsHQPSHvrP4earTVPGY5WuBJRqoEj6a8h2iTq1cfh9lQHMlV5o9wfh+njWGcCPEmXbJLPXtM1xNN9Ipf148XsG322jWmmaFpjetgP4FxHVfqyhOvk86pxegLNqSDXY029K0km59/RPr20FmcjDJzMtGvAhWM6rVJAoVu5s00wTOPvhDiyBoECGWbUnO2wB8fo2GzSSdBw74g5UZZA+ab1H5ZkupbRdSfx6RAtHUgq3ELeL3KwRXpp1qgjoMYaLSQ4R1WC5mxV+RUTUCSUWrot9ahv1W/TVYRK1siFtr6oG3YYTpGf1SexE4nWytZBPi+wnsRu9OtFF97wCjUZZZIxkgHhOpPFR1Tm6g8ldEfm9TWo21yF59blBdJ/Yjp1XGxvDMkA1T+EVCu"
    ];
    helios = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIUIgquR5rOTZdnTKZXoU+ekiKRpoigpC61w5oXTeuT8"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA3e5jW8TiB7X/pKkF9pIU1rWSBJtjXHz4W5phQYX8WTy9wWNSQk8FsZdbEIWBjMcXZ8QnSeSgo1lSJ0K2kSqeC7Em+1p1Vq7HnQbprABds9PGNcaYtDbF1GoFmOD++FO7pFpodTc0hbioAA5UU9cMLGW4l7KH0YckZDuKnSae50xG72Fm8H+MSQ5lVQAVAJUWBfbBcVmmMrVbdyuUi8HMQ+0imTXh3MXe+vbhy825pkgjlJMKdZoFOkL68bQUu6vvCtLFivwttpuDYLrbrDaWw1FErxKvCuxIiDVKRZXf9+uGHPT/2JngwssZVU31KIjQGV6roXEw9xIG6GHBBaz+oI3xIyww4yuN2kKawFl1tT62My6l9SXTOLwTkB7kQrxZR+BRmsg/jTcjma8/v6dz6DskoUeY+glEP4U2oKr1PUFRvDuIX6m4fVd32DEaTUd/TVvgZ+0cbr2T05B/xjDKVXOVWTKU4vL55yhO8CDxD8TrFvdGdXtumEren8N82Hk1+mepgCuPCKuuPq3wwiDsFluO5xCPd2lV9fEESCJ5wsTZjMTfK/vBq5/WpJe/k+iea5gyeCKYORlfGaH82lS44MiE4TzOMxmlS8LspLu0YMPS+FIXR1VJ/z9znpxyZDFi81DiK9FJdinUxlD78jVU3IFhBy9N06Rq+nRQhJwIyGHBLSYYWwJLw4OPCMc8thOG3jZt90ewXQ8h8GlpZFbHREgeMSzRz6p30GT6IMKTPfNGFUUQEWA6IFHgNr5k64SS3kSZyA06q+RR/fg4alqqN8pT8nq13yb9Q4DfTrqsZCodjK1ncWfel0bwboLI6oZF2ZKWc1ZrUhmhSFljpyAx/0qoh5qftouxRZN790wF++4lUpRpa+hf4Hp/XLOENsZP2jqdsqFQMi1jZcFYc9PXmTLXaUClAUcHnIh4YZMMlj4WoMH/VvwBe8Ov8fIETTk+PRRJ4TKQHmhntiWgstdrI17DtoHlXU2yVvQVatcf42CKoieg39pusHW4i9Y2g4ipejZF18Neq5WDyfFFSKSXWFVleBSakySGnw34qDXZgXjz/ncLN9WwxZQcC0i78gAxzxUcg29lwILjghmeJHyHX2nYNcqsDwaN0LpM9kWQaH1KGXCIYZKtfe5Sw/TwYF5ZvdYd4BJ7juFc/iDDNJ0AiGWeLw2UjoygqoOGJAmTL2uI4ngOn4Wd4kFF9i1OBr8KdzS74dOTRlvS+/QHIfVOVBaZtipNm1jg3hAbBGZuavMPj8fwuomXpxApee+aIIF+A+4XZWIIU5UjCJtUh3IGdnmqpKwT4Uwzf9cAhcS+DCzDskPO3P5/kGMYtKTDvBgIihuaLsrpcNcs1/DzXNxAWGXAk7IuSepz7qdmSgXBzWyCJOfyd5PoRRRX4HxEH7iPiDyrNaWCLWkt4cYm806XwyQaX4P0hZavhFoR6GRFMyrocXnWLtDDI100Rc8+/3oNSqoNSTi2MMi8/Rf3Cv6g1F++H6DH931Fsone41zLXufjccbAWRSqHpBxEemgwKYT2ITpKaGtw3c3d9nixDe5bix1vIxpxbQdvTpl0/w5tDWzDr8z/QPSVZ+z6ArHPp6nsurAGIphbXLASq3AuftuJp7aXeRtWiEDyQldmtwCi79xCe+J9i+zw6k47pSQgs8Sx5OEwkm9NvIcVjsuaijpqiOJB22BPKKHXf3oozA1e507iq2oILcFixthN9mwgVRNISjhfiopoG9l0N6IfssBlh8jnoVRYft1dUn6zQUwc42mX9/rXNgbkPO6solkwPcQ"
    ];
    boreas = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJvkfWlIPiHCpZ4hOcWiI0ZAu+IE+rQFcpJBzpRrcQ4F"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA+rgMz+aN0OXjdNtPijt1OX7JMGm7aA6xDHVz3ia9EfZjv0p+YOANuEFAGpxShU3QuxpHOpX2gTRUsfIdir9VE6rwvyy8L8x65V7wAKdMK0dJ7vBEAyBryvlAAg6wQkLnvgvPsABUxxgbJlBdziUR296z3SyUj+QEXFc83r5/ChghRZsQ1JzlQOvaQv+yeRWBcpa0j5MFZxs8z6ExVeeXacK+0XEnHwkjkmvOH3QnxTnO9F0qpb7Om59oUXAbC0czWmPPeKncVVWkpkVwKdF0pdcdBu4YMNddSrvuaBgxEx14H+rBAf7B2r7gh0DVIONOu3UldhUG86n6OyWljn0cgZ65GDTWJD+Auo2urnNC33bmDd3S2x7ty6vjJ4aEuoBPP1JzAUDWpaNWLirvx3h/N2bF1jCyydORvwtA+IaJt57e1IDQXQJ28qFpe4A8xH6AGqi9y3YZrgQ/PtGA3NAujXiHVrg0aGdKBcwXLgXNZpLDtmEoITKduckO4usVlL7SFTLUUlUwXf0jOd3nFc0QYzwScjN5+iv1U3k0g6tPnMMe4OAiKBS0M9ytH9G0VcNUm+R/Bn0WUi2PhTUAjlxpUNizBwPZjqrn00XQa0hIV1q6Am/YFv41vD6+rlD+bSKjdV4/GTHbtJ+qk+5JXIS11ArAThrUeFWAOaHBY7Unsg1jNFrjoo0M3g4bpIflXZaJVVIqGD6IL60PDVDoHVJVGT6+t0CB63x/5n2ggnhK4+LsRmJcpQh8CvSVpqeByOPofQLDb0bhb1mjdnfTsJaQHMsBBJfoFPavzkI9X/iyNRuWsjX5wcaAX1WbxX3Xl4OC4bb8vIqIzuaXD4PnYW/DQ/dACDNaJFv/MvJfQyG3Zgol4LF6klIRnWwfLhE1RShT/j+zjx76RDc+j8tHDcUf4zNtiaMpCnb3Wqn8indeE2qg3iU41FI065Qqpdw9okz9k3uZzdzp+cu8l1OyLbj0PZ+3hcO8/105DBq31mkfi3a0QLG39204cW5qJxAoIq7pl/LTVXNm3rWI/vGNlpV9/yuVVxTgv0NsiJWJcBUSfalygnLAQW1He6InC9JtmqdzsQHVFr9ljTJEWczT4842mhs6AU3HpKQvy2RntK0t8zeCBmGMILknS8c9FGICj/2mH514DLUFecq6+IYYhVTEnN/sYtuipf5WMfBx7Y2TIu0YX/EehMePrANbB0iCExzsGREEFLgHqs3rpdr7NUjlW77/vR4clZz0oZ9adr+QrQ82gwDsvS1f1QRMLlPxnrMvrE+7Qe0Rtfy5fEtLThRol2jVtgf0vZ4c2IJk0gJ3nBVtpYfciBK+IgXEouxbAHIO14nnKC5SB1jlcRAxe/7719pZdYQ2pOSkWJxwebEnDYEPh9O3G+A1l5hKOgxu46ly4QwSNWdiJBCeW8FmHuF0wcRbdMyL6eOFT/RkNVLoymJrL2hKJvIK7RQu9akSzXjFkV/gma8RLyI2s3/DZGQshjo5JA5WcevphDIZ2lYQ5llID4wEbqzoglESCgI/4O78+r+eortmB/ylXltL1x0VXb419gSkzi7Q70taMsx3/OHg9NbW+vhq2TzXiPDuqjgL1l4TQagLGK8OSWHT4nDgvasNdy9An75R9py62RXXJAJrMstf9/SbNcMCPQh3FEdXyg/A/YJ9EKLyde6pzjd1ClFL1OjF1+gxqUt79unbth5wF6u0vDyzIC8/9/n3CkjDr62dMBVaXln3GCnsgLKIODanXRCczYvJYeMJFD0scMK72FseSoCavwgZPtxHlJWx"
    ];
    file = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILEYbm8ze84+MTHPkM86KqYJEp3UGF0wCUcLYOnk2vE/"
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAJzRFMIwawH9my+9Xc40cUcY15LMEpZzJ8MvWm5pZAiainSKzGhsh/tgpGT1Sui/iYXxE+xXEEtzAGrBCejrqXtqAI58Yf0y219R3dGO+ehbZMK9LXi2pRsXL0KazZ97udoxmEBdxzhRG5mNQEODmkka44Udaso8/6434atQUbzcIsNQKVAqEkfj2OA1TuRwXnVfbQpGQt8qmUHnf+sjuf8WkUsgQrpixxL9UwuGJremrsT6Jk5uAsHJonMoyXP2qbNMYcspU+XMyrYa6CI2Y34is0m2lTlFgUWC2LjiblFaUD/fgPXkT5f4PGRrdRstQ0U8bXLIJ7/qBJaUBDS+jm/W+9F9huM5OREsnBV3k4ndZ9B5paDlNROrBo6Jt2PlO/AoQjqRbUYZwpXwuMHSH0UqPtftQrQIzBHI+t8gEjhT2g2p2GbuyOSq2aqnG7YwW+OtfKaj2XDLcfTzxAu3i80/27HPo/Xuomz9qHZKE+5RMh9TJ/zoocL3+FYJCDBNT4gtY6+OvCKs9mfFkt/2RK5TLW28YGu24a0ISTunHexuPL7bVu2US1cSv++5sdKgPeTIE1DI+o7p8Abt2e8B6qYd/s/VZ8cvAyaVffXJq9+ojF3UfthO3tq5x7HeeL42pLOJWY4cIjHbCwRtNl9LLsf2XrdbRnv4M/lVUd3zb8IRkioP7al5HDG33eEWGqSIQtDoRlnhl/EouuCA5LGNx7WRUo4AdO/UeM5rKmE1c4p3sFKfPFlSZk5R4LrKfTZEalC3Cz7E7YOa58TysXJXmrSli9LjBY4CTvxkNoA6xHXWsQUjq/MPGqfog4Ev6i2aHS/QvSJEpQEGKjGIxwlRfwNa1TgCpmwl17ZC8yUthFaHIIaL3Y2LPAurlmholFwqTT2u3Wmlf19Zy5elAadl0qYLJ95pt+BJhbrl6F2ET7wzneQfHTiNgGmFT62zSRKqYZVpgHyPbxKntETdfQTuPu9arWKpY66oLlaixrgeClGfB4mD0iJpGorVfM67avLRhNhHRZJmOZ8oTSLseFS3yVLBjdFB0OP8XG0YeH2ljQod+1EFn2d7ruGDszLt75AyQQ5XrvD9kfb14LoiAV10IcNYeRvM+UJvqihBgAhzdJ9cwwyQg5zspZZP89c2HmAdK2qJmxdzUOHJ+G5bIbyoDGEKYVLrvg1/K6H0wsyLz1QbMTgiOX9cPNW7HiNT6an2sILgt+Zd5EjA/BSpwARRpJRcQ4oN6HbO5Z53wZo0wU0sKYk3O4AbOCWlvBBKbUMsd77h3YkG3ZAniKUUtrYTTM7BXi1aDQEPjpGnXRYZyb5rXIr7tV8rvKCPtwMvCA4iG/EWbSVHJPETbV4GJTACFcrNBCvLK3fiVwOjaifikpuQBQp9U/g/4L2ZAj5Z90ylri9TVVw74SLSbXlKnTiyGFx4wunNmRVQk1WoMGJ4eIUGXMA51IeqZ+dnu88ZRzBQpUht9BJyjyYSsv9+9jzs8Patp5bvEY/HsUGCv2rGstgt6rczHhOKDYX1VOd9A2YweSrofivsvm1qVzqYDcVpKSl2/w89u2mOL5Fdkc1bmoUecv9O94zY9L7Hjqssj2ntQljQ6YG7OksiRyO3qN3mUl84Lw3U7D1v8O/9FKOTqnWjYBPp6TfDBFfa9bYwIULc9vL2eD0aVrfn2cmEfVJMxiNZc4ghlzR8knehyzfgxm7celN5Vy5ORL3ItdRd4qeidf+xm6SDrcxKFsoJ0OPxv/ZD4O0t9N8gUAkdap51sEEFSfHmuAUh8I4Ptnd6f0bEQ"
    ];
  };

  mldsa44Key = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
  hostSecrets = ../../../secrets + "/${config.networking.hostName}.sops.yaml";
in
{
  # Our hosts, as clients, use each other's hybrid key first: OpenSSH chooses the host key type from its own list, which
  # puts ssh-ed25519 before ssh-mldsa44-ed25519 (20th), so the hybrid keys went unused although known. ^: moved to the
  # front, the rest of the default list kept (hosts without one, Ed25519). Their sshd still offers both keys, for other
  # clients (phones, Paramiko/Ansible): hybrid only, later, step by step.
  programs.ssh.hosts."${lib.concatStringsSep " " (lib.attrNames publicHostKeys)} *.home.karlsen.fr" =
    {
      order = 100;
      HostKeyAlgorithms = "^ssh-mldsa44-ed25519-cert,ssh-mldsa44-ed25519";
    };

  programs.ssh.knownHosts = lib.concatMapAttrs (
    host: keys:
    lib.listToAttrs (
      lib.imap0 (
        i: publicKey:
        lib.nameValuePair "${host}-${toString i}" {
          hostNames = [
            host
            "${host}.home.karlsen.fr"
          ];
          inherit publicKey;
        }
      ) keys
    )
  ) publicHostKeys;

  services.openssh = {
    enable = true;
    authorizedKeysFiles = lib.mkForce [ "/etc/ssh/authorized_keys.d/%u" ];
    # Both, as NixOS 26.11's default (its RSA key left out); the hybrid one if the host has its own secrets file
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ]
    ++ lib.optional (builtins.pathExists hostSecrets) {
      path = mldsa44Key;
      type = "mldsa44-ed25519";
    };
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      X11Forwarding = false;
      LoginGraceTime = 10; # Leaves time for the Yubikey touch (sk keys)
      MaxAuthTries = 3;
      AllowTcpForwarding = lib.mkDefault "no"; # No port forwarding by default (ssh -L, -R, -D); a host can allow it (e.g. hosts/zeus)
    };
    extraConfig = ''
      AllowAgentForwarding no
      ChannelTimeout *=2h
      UnusedConnectionTimeout 1m
      PrintMotd no

      # SSH CA: uncomment once CA infrastructure is in place
      # TrustedUserCAKeys /etc/ssh/user_ca_key.pub
      # RevokedKeys /etc/ssh/revoked_keys
      # HostCertificate /etc/ssh/ssh_host_ed25519_key-cert.pub
    '';
  };

  # The hybrid host key from the host's secrets: a link at its path (sshd follows it; root's, 0400). Activation installs
  # it before sshd starts at boot. Not restartUnits: restarting units from activation is deprecated since NixOS 26.11
  # (switch-to-configuration warns); a replaced key needs `systemctl restart sshd`.
  sops.secrets.ssh_host_mldsa44_ed25519_key = lib.mkIf (builtins.pathExists hostSecrets) {
    sopsFile = hostSecrets;
    path = mldsa44Key;
  };
}
